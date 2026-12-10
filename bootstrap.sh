#!/usr/bin/env bash
# One-line install for dataden. In a fresh Ubuntu (WSL) terminal:
#   curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
# Downloads the repo to ~/dataden (or updates it) and runs install.sh.
# Extra arguments go to install.sh, e.g.:  ... | bash -s -- --profile azure
set -euo pipefail

main() {
  local repo="${DATADEN_REPO:-https://github.com/rubenclaes/dataden.git}"
  local dir="${DATADEN_DIR:-$HOME/dataden}"

  if ! command -v git >/dev/null 2>&1; then
    echo "==> Installing git (asks for your Linux password)"
    sudo apt-get update -qq && sudo apt-get install -y -qq git ca-certificates >/dev/null
  fi

  if [[ -d $dir/.git ]]; then
    echo "==> Updating $dir"
    git -C "$dir" pull --quiet --ff-only
  else
    echo "==> Downloading dataden to $dir"
    git clone --quiet "$repo" "$dir"
  fi

  # When piped from curl, stdin is the script itself; give the installer the keyboard back
  # so it can ask for your git name and email.
  if [[ -t 1 ]] && { : </dev/tty; } 2>/dev/null; then
    exec "$dir/install.sh" "$@" </dev/tty
  else
    exec "$dir/install.sh" "$@"
  fi
}

# Everything is inside main() so a half-downloaded script never runs partially.
main "$@"
