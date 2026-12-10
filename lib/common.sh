# shellcheck shell=bash
# shellcheck disable=SC2034  # variables are used by the scripts that source this file
# Shared helpers for install.sh and bin/devbox.

if [[ -t 1 ]]; then
  C_BOLD=$'\e[1m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_RED=$'\e[31m' C_CYAN=$'\e[36m' C_OFF=$'\e[0m'
else
  C_BOLD='' C_GREEN='' C_YELLOW='' C_RED='' C_CYAN='' C_OFF=''
fi

step() { printf '\n%s==> %s%s\n' "$C_BOLD$C_CYAN" "$*" "$C_OFF"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓%s %s\n' "$C_GREEN" "$C_OFF" "$*"; }
warn() { printf '    %s!%s %s\n' "$C_YELLOW" "$C_OFF" "$*" >&2; }
fail() { printf '    %s✗%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; }
die()  { printf '%s✗ %s%s\n' "$C_RED" "$*" "$C_OFF" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# Print a package list file without comments or blank lines.
read_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^[[:space:]]*$/d' "$1"; }

is_wsl() { grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; }

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/analyst-dev-box"
PROFILES_FILE="$STATE_DIR/profiles"
VALID_PROFILES=(azure dev)
BREW_BIN=/home/linuxbrew/.linuxbrew/bin/brew
PYTHON_VERSION=3.13
MSSQL_TOOLS_BIN=/opt/mssql-tools18/bin

load_brew() {
  if [[ -x $BREW_BIN ]]; then eval "$("$BREW_BIN" shellenv)"; fi
}

saved_profiles() {
  if [[ -f $PROFILES_FILE ]]; then sed -e 's/[ ,]/\n/g' "$PROFILES_FILE" | sed '/^$/d'; fi
}

has_profile() { saved_profiles | grep -qxF "$1"; }

# Windows %USERPROFILE% as a Linux path, empty when not on WSL.
windows_home() {
  is_wsl && have cmd.exe || return 0
  local p
  p=$(cd /mnt/c 2>/dev/null && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')
  if [[ -n $p ]]; then wslpath "$p"; fi
}
