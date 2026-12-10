# shellcheck shell=bash
# The dataden logo. `show_logo` animates it (about a second) on a real terminal:
# a colour wipe, a growing sparkline and a typed tagline. Any key skips to the end
# (the key isn't swallowed, so typeahead still reaches your shell).
# Static fallback for NO_COLOR, TERM=dumb or narrow terminals; nothing when not on a terminal.

# shellcheck disable=SC1003  # the backslashes are part of the drawing
LOGO_LINES=(
  ' ___       _        ___'
  '|   \ __ _| |_ __ _|   \ ___ _ _'
  '| |) / _` |  _/ _` | |) / -_) '"'"' \'
  '|___/\__,_|\__\__,_|___/\___|_||_|'
)
LOGO_COLORS=(51 45 39 33)                 # cyan -> blue gradient, one per line (256-colour)
LOGO_BARS=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
LOGO_SPARK=(2 3 5 4 6 7 5 7 8 6)          # bar heights (1-8) of the little chart
LOGO_SPARK_COLORS=(45 39 33 63 99 135 141 177 213 219)   # blue -> purple -> pink
LOGO_TAGLINE='a cozy den for your data'

_logo_skip=0
_logo_wait() {                            # sleep $1 seconds unless a key was pressed
  if [[ $_logo_skip -eq 1 ]]; then return 0; fi
  if read -r -t 0 2>/dev/null; then _logo_skip=1; return 0; fi
  sleep "$1"
}

_logo_spark() {                           # print the sparkline with bars capped at height $1
  local cap=$1 h out='' i=0
  for h in "${LOGO_SPARK[@]}"; do
    if (( h > cap )); then h=$cap; fi
    out+="\e[38;5;${LOGO_SPARK_COLORS[i]}m${LOGO_BARS[h - 1]}"
    i=$((i + 1))
  done
  printf '%b\e[0m' "$out"
}

_logo_static() {
  local line
  for line in "${LOGO_LINES[@]}"; do printf '  %s\n' "$line"; done
  printf '  %s\n\n' "$LOGO_TAGLINE"
}

show_logo() {
  [[ -t 1 ]] || return 0
  if [[ -n ${NO_COLOR:-} || ${TERM:-dumb} == dumb || ${COLUMNS:-$(tput cols 2>/dev/null || echo 80)} -lt 40 ]]; then
    _logo_static
    return 0
  fi

  local n=${#LOGO_LINES[@]} width=0 line col i stty_saved=''
  for line in "${LOGO_LINES[@]}"; do if (( ${#line} > width )); then width=${#line}; fi; done

  # Let keypresses be seen without Enter (and without echo) while animating; restore after.
  if [[ -t 0 ]]; then stty_saved=$(stty -g 2>/dev/null) && stty -icanon -echo min 0 2>/dev/null; fi
  _logo_restore() {
    printf '\e[0m\e[?25h'                              # reset colour, show cursor
    if [[ -n $stty_saved ]]; then stty "$stty_saved" 2>/dev/null; fi
  }
  trap '_logo_restore; trap - INT; kill -INT $$' INT   # Ctrl-C mid-animation leaves the terminal usable
  printf '\e[?25l'                                      # hide cursor
  _logo_skip=0

  # 1. Colour wipe, left to right.
  for ((i = 0; i < n; i++)); do printf '\n'; done
  for ((col = 2; col <= width + 2; col += 2)); do
    if [[ $_logo_skip -eq 1 ]]; then col=$((width + 2)); fi
    printf '\e[%dA' "$n"
    for ((i = 0; i < n; i++)); do
      printf '\r\e[K  \e[1;38;5;%sm%s\e[0m\n' "${LOGO_COLORS[i]}" "${LOGO_LINES[i]:0:col}"
    done
    _logo_wait 0.014
  done

  # 2. Sparkline grows, 3. tagline types in.
  local cap
  for ((cap = 1; cap <= 8; cap++)); do
    if [[ $_logo_skip -eq 1 ]]; then cap=8; fi
    printf '\r\e[K  '; _logo_spark "$cap"
    _logo_wait 0.035
  done
  for ((i = 1; i <= ${#LOGO_TAGLINE}; i += 2)); do
    if [[ $_logo_skip -eq 1 ]]; then i=${#LOGO_TAGLINE}; fi
    printf '\r\e[K  '; _logo_spark 8; printf '  \e[38;5;250m%s\e[0m' "${LOGO_TAGLINE:0:i}"
    _logo_wait 0.012
  done
  printf '\r\e[K  '; _logo_spark 8; printf '  \e[38;5;250m%s\e[0m\n\n' "$LOGO_TAGLINE"

  _logo_restore
  trap - INT
}
