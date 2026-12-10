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
# shellcheck source=lib/pulsar.sh
source "$DATADEN_HOME/lib/pulsar.sh"

usage() {
  cat <<EOF
Usage: ./install.sh [options]

  -p, --profile LIST   add optional profiles (comma separated): ${VALID_PROFILES[*]}
                         azure  Azure CLI (az)
                         dev    Node, Java, Go, kubectl + developer VS Code extensions
  -y, --yes            never prompt (git name/email from DATADEN_GIT_NAME / DATADEN_GIT_EMAIL)
      --dry-run        run the checks and questions, show the plan, change nothing
      --skip-vscode    don't install VS Code extensions or settings
      --no-windows     don't run the Windows-side setup (font, VS Code WSL extension)
  -h, --help           show this help

Profiles are remembered, so later runs and 'dataden update' keep them.
EOF
}

ASSUME_YES=0
DRY_RUN=0
SKIP_VSCODE=0
NO_WINDOWS=0
NEW_PROFILES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--profile) NEW_PROFILES="${2:-}"; shift 2 ;;
    --profile=*)  NEW_PROFILES="${1#*=}"; shift ;;
    -y|--yes)     ASSUME_YES=1; shift ;;
    --dry-run)    DRY_RUN=1; shift ;;
    --skip-vscode) SKIP_VSCODE=1; shift ;;
    --no-windows) NO_WINDOWS=1; shift ;;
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

# A failed step ends with a calm explanation instead of a wall of text.
CURRENT_STAGE="getting started"
on_error() {
  [[ $BASH_SUBSHELL -eq 0 ]] || return 0
  trap - ERR
  printf '\n%s  Something went wrong during: %s%s\n' "$C_BOLD$C_RED" "$CURRENT_STAGE" "$C_OFF"
  cat <<HELP
  Nothing is broken: every step is safe to repeat. Run the same command again and it
  continues where it stopped. If it fails again, the details are in:
    $(tilde "$LOG_FILE")
HELP
}
set -E
trap on_error ERR

declare -A STAGE_TITLE=(
  [step_apt]="Ubuntu packages and updates"
  [step_azure]="Azure CLI"
  [step_brew]="Command-line tools (Homebrew)"
  [step_dotfiles]="Shell, git and Pulsar settings"
  [step_ohmyzsh]="zsh and prompt"
  [step_windows]="Windows side: font and VS Code WSL extension"
  [step_vscode]="VS Code extensions"
)
STAGE_NO=0
STAGE_TOTAL=0
stage() {   # prints "[n/N] title" for the calling step function
  STAGE_NO=$((STAGE_NO + 1))
  CURRENT_STAGE=${STAGE_TITLE[${FUNCNAME[1]}]}
  set -- "$CURRENT_STAGE"
  printf '\n%s[%d/%d] %s%s\n' "$C_BOLD$C_CYAN" "$STAGE_NO" "$STAGE_TOTAL" "$1" "$C_OFF"
}

ask_yn() {   # ask_yn "Question" Y|N -> 0 for yes
  local answer hint="[Y/n]"
  [[ $2 == N ]] && hint="[y/N]"
  read -rp "    $1 $hint " answer
  answer=${answer:-$2}
  [[ $answer == [yY]* ]]
}

# ---------------------------------------------------------------------------
check_system() {
  step "Checking your system"
  if [[ -n ${DATADEN_FETCHED:-} ]]; then ok "$DATADEN_FETCHED"; fi
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ ${ID:-} == ubuntu ]] || die "dataden needs Ubuntu (this is ${PRETTY_NAME:-unknown})."
  if [[ ${VERSION_ID:-} == 24.04 ]]; then ok "Ubuntu $VERSION_ID"; else warn "Made for Ubuntu 24.04; you have ${VERSION_ID:-?}. Continuing anyway."; fi
  if is_wsl; then ok "Running in WSL"; else warn "Not running in WSL: the Windows-side setup is skipped."; NO_WINDOWS=1; fi
  [[ $EUID -ne 0 ]] || die "Run this as your normal user, not root."
  if curl -fsS --max-time 10 -o /dev/null https://github.com 2>/dev/null; then
    ok "Internet connection"
  else
    die "Can't reach github.com. On a VPN? In Windows, edit %USERPROFILE%\\.wslconfig: set networkingMode=mirrored under [wsl2], run 'wsl --shutdown' in PowerShell, reopen Ubuntu and try again."
  fi
  local free_gb
  free_gb=$(df -Pk "$HOME" | awk 'NR == 2 {print int($4 / 1048576)}')
  if [[ ${free_gb:-0} -ge 4 ]]; then ok "${free_gb} GB free disk space"; else warn "Only ${free_gb} GB free; about 4 GB is needed."; fi
}

# Every question is asked here, before any work starts, so the rest runs unattended.
interview() {
  GIT_NAME=$(git config --global user.name 2>/dev/null || true)
  GIT_EMAIL=$(git config --global user.email 2>/dev/null || true)
  DO_PULSAR=0
  DO_WINDOWS=0
  if [[ $NO_WINDOWS -eq 0 && $FIRST_RUN -eq 1 ]]; then DO_WINDOWS=1; fi

  if [[ $ASSUME_YES -eq 1 ]]; then
    GIT_NAME=${GIT_NAME:-${DATADEN_GIT_NAME:-}}
    GIT_EMAIL=${GIT_EMAIL:-${DATADEN_GIT_EMAIL:-}}
    return 0
  fi

  if [[ $FIRST_RUN -eq 1 ]]; then
    step "What dataden will set up"
    cat <<PLAN
    - Ubuntu updates and the basics (git, zsh, curl)
    - AsyncAPI and OpenAPI tools: dataden spec check / diff, VS Code previews
    - A read-only Pulsar browser: dataden pulsar topics / peek / stats
    - A friendly terminal: zsh, a clean prompt, fuzzy history search (Ctrl-R)
    - VS Code extensions for specs, Markdown and Git$([[ $NO_WINDOWS -eq 0 ]] && printf '\n    - On Windows: the terminal font and the VS Code WSL extension')

    Takes about 5-10 minutes. Your Linux password is asked once.
PLAN
    step "A few questions first (then it runs by itself)"
  fi
  if [[ -z $GIT_NAME ]]; then
    while [[ -z $GIT_NAME ]]; do read -rp "    Your full name (for git): " GIT_NAME; done
  fi
  if [[ -z $GIT_EMAIL ]]; then
    while [[ $GIT_EMAIL != *@* ]]; do read -rp "    Your work email (for git): " GIT_EMAIL; done
  fi
  if [[ $FIRST_RUN -eq 1 && ! -f $PULSAR_CONF ]] && ask_yn "Connect to a Pulsar cluster now? (needs the admin URL and a token; can be done later)" N; then
    pulsar_prompt
    DO_PULSAR=1
  fi
  if [[ $DO_WINDOWS -eq 1 ]] && ! ask_yn "Also set up the Windows side (terminal font + VS Code WSL extension)?" Y; then
    DO_WINDOWS=0
  fi
  if [[ $FIRST_RUN -eq 1 && $DRY_RUN -eq 0 ]]; then
    ask_yn "Ready to start?" Y || { info "Nothing was changed. Run the same command again when you're ready."; exit 0; }
  fi
}

get_sudo() {
  if ! sudo -n true 2>/dev/null; then
    info "Enter your Linux password (needed for system packages, asked once):"
  fi
  sudo -v || die "Can't continue without sudo."
  # Keep sudo alive until this script exits (Homebrew and apt can take a while).
  # Its output is detached so it never holds a pipe (e.g. `dataden update | tee`) open.
  ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) >/dev/null 2>&1 &
  SUDO_KEEPALIVE_PID=$!
}

setup_profiles() {
  local p
  for p in ${NEW_PROFILES//,/ }; do
    [[ " ${VALID_PROFILES[*]} " == *" $p "* ]] || die "Unknown profile '$p'. Valid: ${VALID_PROFILES[*]}"
  done
  [[ $DRY_RUN -eq 0 ]] || return 0
  mkdir -p "$STATE_DIR"
  for p in ${NEW_PROFILES//,/ }; do
    has_profile "$p" || echo "$p" >>"$PROFILES_FILE"
  done
  touch "$PROFILES_FILE"
}

apt_install() {
  run_quiet "apt install $*" sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

step_apt() {
  stage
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

step_azure() {
  has_profile azure || return 0
  stage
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
  stage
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

step_ohmyzsh() {
  stage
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
  stage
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
  if [[ -n $GIT_NAME && -z $(git config --global user.name || true) ]]; then git config --global user.name "$GIT_NAME"; fi
  if [[ -n $GIT_EMAIL && -z $(git config --global user.email || true) ]]; then git config --global user.email "$GIT_EMAIL"; fi
  if [[ -n $(git config --global user.name || true) && -n $(git config --global user.email || true) ]]; then
    ok "git identity set"
  else
    warn "git name/email not set. Run: git config --global user.name \"..\"; git config --global user.email \"..\""
  fi

  if [[ $DO_PULSAR -eq 1 ]]; then
    pulsar_save "$PULSAR_NEW_URL" "$PULSAR_NEW_TOKEN"
    ok "Pulsar connection saved (only readable by you)"
  fi

  # Optional: when logged in to GitHub, git uses that login for your own repos.
  if gh auth status >/dev/null 2>&1; then
    gh auth setup-git >/dev/null 2>&1 && ok "git uses your GitHub login (gh)"
  fi
}

step_vscode() {
  [[ $SKIP_VSCODE -eq 0 ]] || return 0
  stage
  local win_code
  win_code="$(windows_home)/AppData/Local/Programs/Microsoft VS Code/bin"
  if ! have code && [[ -x $win_code/code ]]; then PATH="$PATH:$win_code"; fi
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

step_windows() {
  stage
  if "$DATADEN_HOME/bin/dataden" windows; then
    ok "Windows side ready"
  else
    warn "Windows setup didn't finish. Run it later with: dataden windows"
  fi
}

finish() {
  local elapsed=$((SECONDS - START_SECONDS))
  touch "$STATE_DIR/installed"
  CURRENT_STAGE="final check"
  step "Health check"
  "$DATADEN_HOME/bin/dataden" doctor --quiet || true
  if [[ $FIRST_RUN -eq 1 ]]; then
    cat <<NEXT

  ${C_BOLD}${C_GREEN}dataden is ready${C_OFF} (took $((elapsed / 60))m $((elapsed % 60))s). Open a new Ubuntu terminal, then try:

    dataden spec check          validate the AsyncAPI/OpenAPI files in a folder
    dataden pulsar topics T/NS  list Pulsar topics$([[ $DO_PULSAR -eq 0 ]] && printf ' (first: dataden pulsar setup)')
    dataden help                everything else

  Updates: the terminal tells you when there's something new; then run  dataden update
NEXT
  else
    ok "Up to date (took $((elapsed / 60))m $((elapsed % 60))s). Details: $(tilde "$LOG_FILE")"
  fi
}

check_system
setup_profiles
interview

STAGES=(step_apt)
if has_profile azure; then STAGES+=(step_azure); fi
STAGES+=(step_brew step_dotfiles step_ohmyzsh)   # dotfiles before oh-my-zsh, so its installer keeps our ~/.zshrc
if [[ $DO_WINDOWS -eq 1 ]]; then STAGES+=(step_windows); fi
if [[ $SKIP_VSCODE -eq 0 ]]; then STAGES+=(step_vscode); fi
STAGE_TOTAL=${#STAGES[@]}

if [[ $DRY_RUN -eq 1 ]]; then
  step "Plan (dry run: nothing was changed)"
  for i in "${!STAGES[@]}"; do info "[$((i + 1))/$STAGE_TOTAL] ${STAGE_TITLE[${STAGES[i]}]}"; done
  exit 0
fi

get_sudo
for fn in "${STAGES[@]}"; do "$fn"; done
finish
