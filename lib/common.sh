# shellcheck shell=bash
# shellcheck disable=SC2034  # variables are used by the scripts that source this file
# Shared helpers for install.sh and bin/dataden.

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  C_BOLD=$'\e[1m' C_DIM=$'\e[2m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_RED=$'\e[31m' C_CYAN=$'\e[36m' C_OFF=$'\e[0m'
  C_ACCENT=$'\e[38;5;39m' C_PINK=$'\e[38;5;213m'
else
  C_BOLD='' C_DIM='' C_GREEN='' C_YELLOW='' C_RED='' C_CYAN='' C_OFF='' C_ACCENT='' C_PINK=''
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

fmt_duration() {   # 75 -> "1m 15s", 9 -> "9s"
  if (($1 < 60)); then printf '%ds' "$1"; else printf '%dm %02ds' $(($1 / 60)) $(($1 % 60)); fi
}

# Spinners only on a real terminal; CI logs and pipes get plain, calm output.
spinner_enabled() { [[ -t 1 && ${TERM:-dumb} != dumb && -z ${CI:-} && -z ${DATADEN_NO_SPINNER:-} ]]; }

# _spinner "label" OUTPUT_FILE: runs in the background next to a long command and draws
#   ⠹ label (12s) · latest line of the command's output
# It stops by itself when the script that started it exits.
_spinner() {
  local label=$1 out=$2 parent=$$ start=$SECONDS i=0 cols elapsed detail='' head room
  local frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  cols=$(tput cols 2>/dev/null || echo 80)
  while kill -0 "$parent" 2>/dev/null; do
    if ((i % 5 == 0)); then
      detail=$(tail -n 1 "$out" 2>/dev/null | tr '\r' '\n' | tail -n 1 |
        LC_ALL=C sed -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' -e 's/^[[:space:]]*//' | LC_ALL=C tr -cd '[:print:]' || true)
    fi
    elapsed=$((SECONDS - start))
    head=$label
    if ((elapsed >= 2)); then head+=" ($(fmt_duration "$elapsed"))"; fi
    room=$((cols - ${#head} - 12))
    printf '\r\e[K    %s%s%s %s' "$C_ACCENT" "${frames[i % 10]}" "$C_OFF" "$head"
    if [[ -n $detail ]] && ((room > 12)); then
      if ((${#detail} > room)); then detail="${detail:0:room-1}…"; fi
      printf '  %s%s%s' "$C_DIM" "$detail" "$C_OFF"
    fi
    i=$((i + 1))
    sleep 0.1
  done
}

# run_quiet [--soft] "what" cmd args...
# Runs a chatty command with its output appended to $LOG_FILE (also kept in $LAST_OUTPUT so the
# caller can summarise it). On a terminal a spinner shows progress meanwhile. On failure, shows
# the last lines unless --soft. Returns the exit code.
run_quiet() {
  local soft=0 rc=0 spinner_pid=''
  if [[ $1 == --soft ]]; then soft=1; shift; fi
  local what=$1; shift
  [[ -n $LAST_OUTPUT ]] || LAST_OUTPUT=$(mktemp)
  : >"$LAST_OUTPUT"
  if spinner_enabled; then
    printf '\e[?25l'
    _spinner "$what" "$LAST_OUTPUT" &
    spinner_pid=$!
  fi
  # The command stays in the foreground, so Ctrl-C reaches it as usual.
  "$@" >"$LAST_OUTPUT" 2>&1 || rc=$?
  if [[ -n $spinner_pid ]]; then
    kill "$spinner_pid" 2>/dev/null || true
    wait "$spinner_pid" 2>/dev/null || true
    printf '\r\e[K\e[?25h'
  fi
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

asyncapi_tracking_off() { grep -q '"analyticsEnabled": *"false"' "${ASYNCAPI_METRICS_CONFIG_PATH:-$HOME/.asyncapi-analytics}" 2>/dev/null; }

# Windows %USERPROFILE% as a Linux path, empty when not on WSL.
windows_home() {
  is_wsl && have cmd.exe || return 0
  local p
  p=$(cd /mnt/c 2>/dev/null && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')
  if [[ -n $p ]]; then wslpath "$p"; fi
}
