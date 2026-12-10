#!/usr/bin/env bash
# analyst-dev-box installer for Ubuntu on WSL.
# Safe to re-run: every step checks first and only changes what is missing or outdated.
# `devbox update` pulls the latest repo version and runs this script again.
set -euo pipefail

DEVBOX_HOME="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=lib/common.sh
source "$DEVBOX_HOME/lib/common.sh"

usage() {
  cat <<EOF
Usage: ./install.sh [options]

  -p, --profile LIST   add optional profiles (comma separated): ${VALID_PROFILES[*]}
                         azure  Azure CLI (az)
                         dev    Node, Java, Go, kubectl + developer VS Code extensions
  -y, --yes            never prompt (git name/email from DEVBOX_GIT_NAME / DEVBOX_GIT_EMAIL)
      --skip-vscode    don't install VS Code extensions or settings
  -h, --help           show this help

Profiles are remembered, so later runs and 'devbox update' keep them.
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

  info "Some steps need sudo; you may be asked for your Linux password once."
  sudo -v || die "sudo is required."
  # Keep sudo alive until this script exits (Homebrew and apt can take a while).
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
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
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@" >/dev/null
}

step_apt() {
  step "System packages (apt)"
  local pkgs=()
  mapfile -t pkgs < <(read_list "$DEVBOX_HOME/packages/apt.txt")
  sudo apt-get update -qq
  apt_install "${pkgs[@]}"
  info "Applying Ubuntu security and bug-fix updates..."
  sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -qq >/dev/null
  ok "apt packages installed and up to date"
}

step_sqlserver() {
  step "SQL Server ODBC driver + sqlcmd"
  if ! dpkg -s packages-microsoft-prod >/dev/null 2>&1; then
    local tmp
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/packages-microsoft-prod.deb" \
      "https://packages.microsoft.com/config/ubuntu/${UBUNTU_VERSION}/packages-microsoft-prod.deb"
    sudo dpkg -i "$tmp/packages-microsoft-prod.deb" >/dev/null
    rm -rf "$tmp"
    sudo apt-get update -qq
  fi
  info "Installing Microsoft ODBC Driver 18 (accepts the Microsoft EULA: https://aka.ms/odbc18eula)"
  sudo ACCEPT_EULA=Y DEBIAN_FRONTEND=noninteractive apt-get install -y -qq msodbcsql18 mssql-tools18 >/dev/null
  ok "ODBC Driver 18 for SQL Server + sqlcmd/bcp in $MSSQL_TOOLS_BIN"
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
    sudo apt-get update -qq
  fi
  apt_install azure-cli
  ok "az $(az version --query '"azure-cli"' -o tsv 2>/dev/null)"
}

step_brew() {
  step "Homebrew packages"
  if [[ ! -x $BREW_BIN ]]; then
    info "Installing Homebrew (a few minutes)..."
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" >/dev/null
  fi
  load_brew
  export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_CLEANUP=1
  brew update --quiet >/dev/null 2>&1 || warn "brew update failed (offline?); using cached package info"
  brew bundle --file "$DEVBOX_HOME/packages/Brewfile.base"
  if has_profile dev; then brew bundle --file "$DEVBOX_HOME/packages/Brewfile.dev"; fi
  brew cleanup --quiet >/dev/null 2>&1 || true
  ok "Homebrew packages installed and up to date"
}

step_python() {
  step "Python $PYTHON_VERSION (managed by uv)"
  uv python install "$PYTHON_VERSION" --quiet
  ok "$(uv python find "$PYTHON_VERSION")"
}

step_ohmyzsh() {
  step "zsh + oh-my-zsh"
  if [[ ! -d $HOME/.oh-my-zsh ]]; then
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
      "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended >/dev/null
  else
    git -C "$HOME/.oh-my-zsh" pull --quiet --ff-only 2>/dev/null || warn "Could not update oh-my-zsh (local changes?)"
  fi
  local dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins" repo name
  for repo in zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting zsh-users/zsh-history-substring-search; do
    name=${repo#*/}
    if [[ -d $dir/$name/.git ]]; then
      git -C "$dir/$name" pull --quiet --ff-only 2>/dev/null || warn "Could not update $name"
    else
      git clone --quiet --depth 1 "https://github.com/$repo" "$dir/$name"
    fi
  done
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
    backup="$dst.pre-devbox.$(date +%Y%m%d%H%M%S)"
    mv "$dst" "$backup"
    warn "Moved your existing $(basename "$dst") to $backup (copy anything you need into ~/.zshrc.local)"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -s "$src" "$dst"
}

step_dotfiles() {
  step "Shell and git configuration"
  link "$DEVBOX_HOME/dotfiles/zshrc" "$HOME/.zshrc"
  link "$DEVBOX_HOME/bin/devbox" "$HOME/.local/bin/devbox"
  if [[ ! -f $HOME/.zshrc.local ]]; then
    cp "$DEVBOX_HOME/dotfiles/zshrc.local.example" "$HOME/.zshrc.local"
  fi
  ok "~/.zshrc -> repo (your own settings go in ~/.zshrc.local)"

  # Shared git defaults are included from the repo; identity stays in ~/.gitconfig.
  local inc="$DEVBOX_HOME/dotfiles/gitconfig"
  if ! git config --global --get-all include.path 2>/dev/null | grep -qxF "$inc"; then
    git config --global --add include.path "$inc"
  fi
  local name email
  name=$(git config --global user.name || true)
  email=$(git config --global user.email || true)
  if [[ -z $name ]]; then
    name=${DEVBOX_GIT_NAME:-}
    if [[ -z $name && $ASSUME_YES -eq 0 ]]; then read -rp "    Your full name for git commits: " name; fi
    [[ -n $name ]] && git config --global user.name "$name"
  fi
  if [[ -z $email ]]; then
    email=${DEVBOX_GIT_EMAIL:-}
    if [[ -z $email && $ASSUME_YES -eq 0 ]]; then read -rp "    Your email for git commits: " email; fi
    [[ -n $email ]] && git config --global user.email "$email"
  fi
  if [[ -n $(git config --global user.name || true) && -n $(git config --global user.email || true) ]]; then
    ok "git identity set"
  else
    warn "git name/email not set. Run: git config --global user.name \"..\"; git config --global user.email \"..\""
  fi

  if gh auth status >/dev/null 2>&1; then
    gh auth setup-git >/dev/null 2>&1 && ok "git uses your GitHub login (gh)"
  else
    warn "Not logged in to GitHub yet. Run: gh auth login"
  fi
}

step_vscode() {
  [[ $SKIP_VSCODE -eq 0 ]] || return 0
  step "VS Code (WSL side)"
  if ! have code; then
    warn "'code' not found. Install VS Code on Windows (see README), open a new Ubuntu terminal, then run: devbox update"
    return 0
  fi
  local lists=("$DEVBOX_HOME/packages/vscode-extensions.base.txt")
  has_profile dev && lists+=("$DEVBOX_HOME/packages/vscode-extensions.dev.txt")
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
  local machine="$HOME/.vscode-server/data/Machine/settings.json" defaults="$DEVBOX_HOME/vscode/machine-settings.json"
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
  step "Done"
  "$DEVBOX_HOME/bin/devbox" doctor --quiet || true
  cat <<EOF

  Next:
    1. Close this terminal and open a new Ubuntu one (zsh + new prompt).
    2. Not logged in to GitHub?  gh auth login
    3. First time on this PC?    devbox windows   (font, VS Code WSL extension, .wslconfig)
    4. Start an analysis:        devbox new my-analysis && code my-analysis

  Keep everything current with:  devbox update
EOF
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
