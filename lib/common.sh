# shellcheck shell=bash
# shellcheck disable=SC2034  # variables are used by the scripts that source this file
# Shared helpers for install.sh and bin/dataden.

if [[ -t 1 ]]; then
  C_BOLD=$'\e[1m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_RED=$'\e[31m' C_CYAN=$'\e[36m' C_OFF=$'\e[0m'
else
  C_BOLD='' C_GREEN='' C_YELLOW='' C_RED='' C_CYAN='' C_OFF=''
fi

step() { printf '\n%s==> %s%s\n' "$C_BOLD$C_CYAN" "$*" "$C_OFF"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓%s %s\n' "$C_GREEN" "$C_OFF" "$*"; }
warn() { printf '    %s!%s %s\n' "$C_YELLOW" "$C_OFF" "$*"; }
fail() { printf '    %s✗%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; }
die()  { printf '%s✗ %s%s\n' "$C_RED" "$*" "$C_OFF" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
tilde() { printf '%s' "${1/#"$HOME"/\~}"; }   # /home/you/x -> ~/x for messages

# Print a package list file without comments or blank lines.
read_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^[[:space:]]*$/d' "$1"; }

is_wsl() { grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; }

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dataden"
PROFILES_FILE="$STATE_DIR/profiles"
VALID_PROFILES=(azure dev)
BREW_BIN=/home/linuxbrew/.linuxbrew/bin/brew

LOG_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/dataden/install.log"
LAST_OUTPUT=""   # temp file holding the output of the last run_quiet command

# run_quiet [--soft] "what" cmd args...
# Runs a chatty command with its output appended to $LOG_FILE (also kept in $LAST_OUTPUT so the
# caller can summarise it). On failure, shows the last lines unless --soft. Returns the exit code.
run_quiet() {
  local soft=0 rc=0
  if [[ $1 == --soft ]]; then soft=1; shift; fi
  local what=$1; shift
  [[ -n $LAST_OUTPUT ]] || LAST_OUTPUT=$(mktemp)
  "$@" >"$LAST_OUTPUT" 2>&1 || rc=$?
  { printf '\n### %s: %s (exit %s)\n' "$what" "$*" "$rc"; cat "$LAST_OUTPUT"; } >>"$LOG_FILE"
  if [[ $rc -ne 0 && $soft -eq 0 ]]; then
    fail "$what failed. Last lines (full log: $(tilde "$LOG_FILE")):"
    tail -n 20 "$LAST_OUTPUT" | sed 's/^/      /' >&2
  fi
  return "$rc"
}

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
