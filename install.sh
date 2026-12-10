#!/usr/bin/env bash
# dataden installer for Ubuntu on WSL.
# Safe to re-run: every step checks first and only changes what is missing or outdated.
# `dataden update` pulls the latest repo version and runs this script again.
set -euo pipefail

DATADEN_HOME="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=lib/common.sh
source "$DATADEN_HOME/lib/common.sh"
# shellcheck source=lib/logo.sh
source "$DATADEN_HOME/lib/logo.sh"

usage() {
  cat <<EOF
Usage: ./install.sh [options]

  -p, --profile LIST   add optional profiles (comma separated): ${VALID_PROFILES[*]}
                         azure  Azure CLI (az)
                         dev    Node, Java, Go, kubectl + developer VS Code extensions
  -y, --yes            never prompt (git name/email from DATADEN_GIT_NAME / DATADEN_GIT_EMAIL)
      --skip-vscode    don't install VS Code extensions or settings
  -h, --help           show this help

Profiles are remembered, so later runs and 'dataden update' keep them.
EOF
}

ASSUME_YES=0
SKIP_VSCODE=0
NEW_PROFILES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--profile) NEW_PROFILES="${2:-}"; shift 2 ;;
    --profile=*)  NEW_PROFILES="${1#*=}"; shift ;;
    -y|--yes)     ASSUME_YES=1; shift ;;
    --skip-vscode) SKIP_VSCODE=1; shift ;;
    -h|--help)    usage; exit 0 ;;
    *) usage; die "Unknown option: $1" ;;
  esac
done
[[ -t 0 ]] || ASSUME_YES=1

[[ -n ${DATADEN_LOGO_SHOWN:-} ]] || show_logo

START_SECONDS=$SECONDS
FIRST_RUN=0
[[ -f $STATE_DIR/installed ]] || FIRST_RUN=1
mkdir -p "$(dirname "$LOG_FILE")"
printf 'dataden install, %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >"$LOG_FILE"
LAST_OUTPUT=$(mktemp)
SUDO_KEEPALIVE_PID=""
cleanup() {
  rm -f "$LAST_OUTPUT"
  if [[ -n $SUDO_KEEPALIVE_PID ]]; then kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; fi
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
preflight() {
  step "Checking system"
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not root (the script uses sudo where needed)."
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ ${ID:-} == ubuntu ]] || die "This installer supports Ubuntu only (found: ${ID:-unknown})."
  [[ ${VERSION_ID:-} == 24.04 ]] || warn "Tested on Ubuntu 24.04; you have ${VERSION_ID:-?}. Continuing anyway."
  UBUNTU_VERSION=$VERSION_ID
  if is_wsl; then ok "Ubuntu $VERSION_ID on WSL"; else warn "Not running in WSL: Windows-specific steps are skipped."; fi

  if ! sudo -n true 2>/dev/null; then
    info "Some steps need sudo: enter your Linux password (asked once)."
  fi
  sudo -v || die "sudo is required."
  # Keep sudo alive until this script exits (Homebrew and apt can take a while).
  # Its output is detached so it never holds a pipe (e.g. `dataden update | tee`) open.
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) >/dev/null 2>&1 &
  SUDO_KEEPALIVE_PID=$!
}

setup_profiles() {
  mkdir -p "$STATE_DIR"
  local p
  for p in ${NEW_PROFILES//,/ }; do
    [[ " ${VALID_PROFILES[*]} " == *" $p "* ]] || die "Unknown profile '$p'. Valid: ${VALID_PROFILES[*]}"
    has_profile "$p" || echo "$p" >>"$PROFILES_FILE"
  done
  touch "$PROFILES_FILE"
  local active
  active=$(saved_profiles | tr '\n' ' ')
  info "Profiles: base ${active}"
}

apt_install() {
  run_quiet "apt install $*" sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

step_apt() {
  step "System packages (apt)"
  local pkgs=()
  mapfile -t pkgs < <(read_list "$DATADEN_HOME/packages/apt.txt")
  run_quiet "apt update" sudo apt-get update
  apt_install "${pkgs[@]}"
  info "Applying Ubuntu security and bug-fix updates..."
  run_quiet "Ubuntu updates" sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
  local n
  n=$(grep -oE '^[0-9]+ upgraded' "$LAST_OUTPUT" | cut -d' ' -f1 || true)
  if [[ ${n:-0} -gt 0 ]]; then ok "Ubuntu: $n package(s) updated"; else ok "Ubuntu packages up to date"; fi
}

step_sqlserver() {
  step "SQL Server ODBC driver + sqlcmd"
  if ! dpkg -s packages-microsoft-prod >/dev/null 2>&1; then
    local tmp
    tmp=$(mktemp -d)
    run_quiet "Download Microsoft repo config" curl -fsSL -o "$tmp/packages-microsoft-prod.deb" \
      "https://packages.microsoft.com/config/ubuntu/${UBUNTU_VERSION}/packages-microsoft-prod.deb"
    run_quiet "Add Microsoft apt repo" sudo dpkg -i "$tmp/packages-microsoft-prod.deb"
    rm -rf "$tmp"
    run_quiet "apt update" sudo apt-get update
  fi
  local before after
  before=$(dpkg-query -W -f='${Version}' msodbcsql18 2>/dev/null || true)
  [[ -n $before ]] || info "Installing Microsoft ODBC Driver 18 (accepts the Microsoft EULA: https://aka.ms/odbc18eula)"
  run_quiet "ODBC driver" sudo ACCEPT_EULA=Y DEBIAN_FRONTEND=noninteractive apt-get install -y msodbcsql18 mssql-tools18
  after=$(dpkg-query -W -f='${Version}' msodbcsql18)
  if [[ -z $before ]]; then
    ok "Installed ODBC Driver 18 for SQL Server ($after), sqlcmd and bcp"
  elif [[ $before != "$after" ]]; then
    ok "ODBC Driver 18 updated: $before -> $after"
  else
    ok "ODBC Driver 18 ($after), sqlcmd and bcp up to date"
  fi
}

step_azure() {
  has_profile azure || return 0
  step "Azure CLI (profile: azure)"
  if [[ ! -f /etc/apt/sources.list.d/azure-cli.sources ]]; then
    sudo mkdir -p /etc/apt/keyrings
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | sudo tee /etc/apt/keyrings/microsoft.gpg >/dev/null
    sudo chmod go+r /etc/apt/keyrings/microsoft.gpg
    printf 'Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: %s\nComponents: main\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/microsoft.gpg\n' \
      "$(lsb_release -cs)" "$(dpkg --print-architecture)" | sudo tee /etc/apt/sources.list.d/azure-cli.sources >/dev/null
    run_quiet "apt update" sudo apt-get update
  fi
  apt_install azure-cli
  ok "az $(az version --query '"azure-cli"' -o tsv 2>/dev/null)"
}

step_brew() {
  step "Homebrew packages"
  if [[ ! -x $BREW_BIN ]]; then
    info "Installing Homebrew (takes a few minutes the first time)..."
    local script
    script=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
    run_quiet "Homebrew install" env NONINTERACTIVE=1 /bin/bash -c "$script"
  fi
  load_brew
  export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_CLEANUP=1
  run_quiet --soft "brew update" brew update || warn "Could not refresh Homebrew (offline?); using cached package info"
  brew_bundle "$DATADEN_HOME/packages/Brewfile.base"
  if has_profile dev; then brew_bundle "$DATADEN_HOME/packages/Brewfile.dev"; fi
  run_quiet --soft "brew cleanup" brew cleanup || true
}

# Install/upgrade one Brewfile and report only what changed.
brew_bundle() {
  local file=$1 installed upgraded total
  info "Checking $(basename "$file") (installs new tools, upgrades outdated ones)..."
  run_quiet "brew bundle $(basename "$file")" brew bundle --file "$file"
  installed=$(sed -n 's/^Installing \([^ ]*\).*/\1/p' "$LAST_OUTPUT" | tr '\n' ' ')
  upgraded=$(sed -n 's/^Upgrading \([^ ]*\).*/\1/p' "$LAST_OUTPUT" | tr '\n' ' ')
  total=$(grep -cE '^(brew|cask) ' "$file" || true)
  [[ -z $installed ]] || ok "Installed: $installed"
  [[ -z $upgraded ]] || ok "Upgraded: $upgraded"
  if [[ -z $installed && -z $upgraded ]]; then ok "All $total tools up to date"; fi
}

step_python() {
  step "Python $PYTHON_VERSION (managed by uv)"
  run_quiet "uv python install" uv python install "$PYTHON_VERSION"
  ok "$("$(uv python find "$PYTHON_VERSION")" --version) ready for projects"
}

step_ohmyzsh() {
  step "zsh + oh-my-zsh"
  if [[ ! -d $HOME/.oh-my-zsh ]]; then
    local script
    script=$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)
    run_quiet "oh-my-zsh install" env RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$script" "" --unattended
  else
    run_quiet --soft "oh-my-zsh update" git -C "$HOME/.oh-my-zsh" pull --ff-only ||
      warn "Could not update oh-my-zsh (offline, or local changes in ~/.oh-my-zsh)"
  fi
  local dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins" repo name
  for repo in zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting zsh-users/zsh-history-substring-search; do
    name=${repo#*/}
    if [[ -d $dir/$name/.git ]]; then
      run_quiet --soft "update $name" git -C "$dir/$name" pull --ff-only || warn "Could not update $name"
    else
      run_quiet "install $name" git clone --depth 1 "https://github.com/$repo" "$dir/$name"
    fi
  done
  ok "oh-my-zsh and plugins up to date"
  local zsh_path current
  zsh_path=$(command -v zsh)
  current=$(getent passwd "$USER" | cut -d: -f7)
  if [[ $current != "$zsh_path" ]]; then
    sudo chsh -s "$zsh_path" "$USER"
    ok "Default shell changed to zsh (takes effect in a new terminal)"
  else
    ok "zsh is the default shell"
  fi
}

# Symlink $2 -> $1, backing up whatever was there before.
link() {
  local src=$1 dst=$2
  if [[ -L $dst && $(readlink -f "$dst") == "$(readlink -f "$src")" ]]; then return 0; fi
  if [[ -e $dst || -L $dst ]]; then
    local backup
    backup="$dst.pre-dataden.$(date +%Y%m%d%H%M%S)"
    mv "$dst" "$backup"
    warn "Moved your existing $(basename "$dst") to $backup (copy anything you need into ~/.zshrc.local)"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -s "$src" "$dst"
}

step_dotfiles() {
  step "Shell and git configuration"
  link "$DATADEN_HOME/dotfiles/zshrc" "$HOME/.zshrc"
  link "$DATADEN_HOME/bin/dataden" "$HOME/.local/bin/dataden"
  if [[ ! -f $HOME/.zshrc.local ]]; then
    cp "$DATADEN_HOME/dotfiles/zshrc.local.example" "$HOME/.zshrc.local"
  fi
  ok "~/.zshrc -> repo (your own settings go in ~/.zshrc.local)"

  # Shared git defaults are included from the repo; identity stays in ~/.gitconfig.
  local inc="$DATADEN_HOME/dotfiles/gitconfig"
  if ! git config --global --get-all include.path 2>/dev/null | grep -qxF "$inc"; then
    git config --global --add include.path "$inc"
  fi
  local name email
  name=$(git config --global user.name || true)
  email=$(git config --global user.email || true)
  if [[ -z $name ]]; then
    name=${DATADEN_GIT_NAME:-}
    if [[ -z $name && $ASSUME_YES -eq 0 ]]; then read -rp "    Your full name for git commits: " name; fi
    [[ -n $name ]] && git config --global user.name "$name"
  fi
  if [[ -z $email ]]; then
    email=${DATADEN_GIT_EMAIL:-}
    if [[ -z $email && $ASSUME_YES -eq 0 ]]; then read -rp "    Your email for git commits: " email; fi
    [[ -n $email ]] && git config --global user.email "$email"
  fi
  if [[ -n $(git config --global user.name || true) && -n $(git config --global user.email || true) ]]; then
    ok "git identity set"
  else
    warn "git name/email not set. Run: git config --global user.name \"..\"; git config --global user.email \"..\""
  fi

  # Optional: when logged in to GitHub, git uses that login for your own repos.
  if gh auth status >/dev/null 2>&1; then
    gh auth setup-git >/dev/null 2>&1 && ok "git uses your GitHub login (gh)"
  fi
}

step_vscode() {
  [[ $SKIP_VSCODE -eq 0 ]] || return 0
  step "VS Code (WSL side)"
  if ! have code; then
    warn "'code' not found. Install VS Code on Windows (see README), open a new Ubuntu terminal, then run: dataden update"
    return 0
  fi
  local lists=("$DATADEN_HOME/packages/vscode-extensions.base.txt")
  has_profile dev && lists+=("$DATADEN_HOME/packages/vscode-extensions.dev.txt")
  local installed want ext added=0
  installed=$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]')
  want=$(cat "${lists[@]}" | sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' | tr '[:upper:]' '[:lower:]' | sort -u)
  for ext in $want; do
    if ! grep -qxF "$ext" <<<"$installed"; then
      info "Installing extension $ext"
      code --install-extension "$ext" --force >/dev/null 2>&1 || warn "Failed to install $ext"
      added=$((added + 1))
    fi
  done
  ok "VS Code extensions present ($added newly installed)"

  # Machine settings apply only to this WSL distro; the user's own keys win.
  local machine="$HOME/.vscode-server/data/Machine/settings.json" defaults="$DATADEN_HOME/vscode/machine-settings.json"
  mkdir -p "$(dirname "$machine")"
  if [[ ! -s $machine ]]; then
    cp "$defaults" "$machine"
    ok "VS Code settings for WSL written"
  elif have jq && jq -e . "$machine" >/dev/null 2>&1; then
    local merged
    merged=$(jq -s '.[0] * .[1]' "$defaults" "$machine")
    if [[ $merged != "$(jq . "$machine")" ]]; then
      printf '%s\n' "$merged" >"$machine"
      ok "VS Code WSL settings: added new defaults, kept your own values"
    else
      ok "VS Code WSL settings up to date"
    fi
  else
    warn "Left $machine alone (contains comments). Defaults are in vscode/machine-settings.json"
  fi
}

finish() {
  local elapsed=$((SECONDS - START_SECONDS))
  touch "$STATE_DIR/installed"
  step "Done in $((elapsed / 60))m $((elapsed % 60))s"
  "$DATADEN_HOME/bin/dataden" doctor --quiet || true
  if [[ $FIRST_RUN -eq 1 ]]; then
    cat <<NEXT

  Next:
    1. Close this terminal and open a new Ubuntu one (zsh + new prompt).
    2. On a Windows PC, run once:  dataden windows   (font, VS Code WSL extension, .wslconfig)
    3. Start an analysis:          dataden new my-analysis && code my-analysis

  Keep everything current with:    dataden update   (the terminal reminds you when there's news)
  Details of this run:             $LOG_FILE
NEXT
  else
    info "Details of this run: $LOG_FILE"
  fi
}

preflight
setup_profiles
step_apt
step_sqlserver
step_azure
step_brew
step_python
step_dotfiles   # before oh-my-zsh, so its installer keeps our ~/.zshrc
step_ohmyzsh
step_vscode
finish
