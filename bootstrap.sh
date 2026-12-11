#!/usr/bin/env bash
# dataden: one-line install. In an Ubuntu (WSL) terminal:
#   curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
# Downloads dataden to ~/dataden (or updates it) and runs the installer.
# Options go to the installer, e.g.:  ... | bash -s -- --dry-run   (show the plan, change nothing)
set -euo pipefail

main() {
  local repo="${DATADEN_REPO:-https://github.com/rubenclaes/dataden.git}"
  local dir="${DATADEN_DIR:-$HOME/dataden}"
  local where=${dir/#"$HOME"/\~}
  local bold='' red='' off='' dim='' accent=''
  if [[ -t 1 ]]; then bold=$'\e[1m' red=$'\e[31m' off=$'\e[0m' dim=$'\e[2m' accent=$'\e[38;5;39m'; fi
  stop() { printf '\r\e[K\n%s  %s%s\n\n' "$bold$red" "$1" "$off"; shift; printf '  %s\n' "$@"; echo; exit 1; }
  status() { if [[ -t 1 ]]; then printf '\r\e[K  %s▁▂▃▅▆▇%s %s%s%s' "$accent" "$off" "$dim" "$1" "$off"; fi; }

  # Friendly stops for the usual first-day mix-ups, before anything is downloaded.
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*)
      stop "This is Git Bash, not Ubuntu." \
        "Open Ubuntu from the Start menu (or type 'wsl' in PowerShell) and run the command there." ;;
    Darwin)
      stop "dataden is made for Ubuntu on Windows (WSL), not macOS." ;;
  esac
  if [[ ! -r /etc/os-release ]] || ! grep -q '^ID=ubuntu' /etc/os-release; then
    stop "dataden needs Ubuntu." "In PowerShell: wsl --install -d Ubuntu-24.04, then run this command in Ubuntu."
  fi
  if [[ $EUID -eq 0 ]]; then
    stop "You're logged in as root, which happens when Ubuntu was set up without a user." \
      "Create your user (replace 'yourname'):" \
      "    adduser yourname && usermod -aG sudo yourname" \
      "    printf '[user]\\ndefault=yourname\\n' >> /etc/wsl.conf" \
      "Then in PowerShell: wsl --shutdown. Reopen Ubuntu and run this command again."
  fi

  if ! command -v git >/dev/null 2>&1; then
    echo "    Installing git first (asks for your Linux password)..."
    sudo apt-get update -qq && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git ca-certificates curl >/dev/null
  fi
  if [[ -d $dir/.git ]]; then
    status "Updating dataden in $where..."
    git -C "$dir" pull --quiet --ff-only ||
      stop "Couldn't update $where." "Do you have local changes there? Check with: git -C $dir status"
    export DATADEN_FETCHED="dataden updated in $where"
  elif [[ -e $dir ]]; then
    stop "$where already exists but isn't dataden." "Move it away, or choose another place: DATADEN_DIR=~/somewhere-else"
  else
    status "Downloading dataden to $where..."
    git clone --quiet "$repo" "$dir" ||
      stop "Couldn't download dataden from GitHub." \
        "No internet in Ubuntu while on a VPN? In %USERPROFILE%\\.wslconfig set networkingMode=mirrored" \
        "under [wsl2], run 'wsl --shutdown' in PowerShell, reopen Ubuntu and try again."
    export DATADEN_FETCHED="dataden downloaded to $where"
  fi
  if [[ -t 1 ]]; then printf '\r\e[K'; fi

  # When piped from curl, stdin is this script; give the installer the keyboard back for its questions.
  if [[ -t 1 ]] && { : </dev/tty; } 2>/dev/null; then
    exec "$dir/install.sh" "$@" </dev/tty
  else
    exec "$dir/install.sh" "$@"
  fi
}

# Everything is inside main() so a half-downloaded script never runs partially.
main "$@"
