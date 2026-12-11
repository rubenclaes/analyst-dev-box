#!/usr/bin/env bash
# See dataden without WSL, in Docker (Docker Desktop or OrbStack). Builds an Ubuntu 24.04 image with
# dataden installed from this checkout, including uncommitted edits. First build ~10 minutes, later ~1.
#   bash tests/try.sh               open the dataden shell (exit with Ctrl-D)
#   bash tests/try.sh screenshots   regenerate docs/screenshot.png and docs/screenshots/*.png
# Things to try: dataden help, dataden doctor, dataden spec check, csv sales.csv,
#   duckdb -c "FROM 'sales.csv'", dataden pulsar topics acme/events, lazygit, zellij, btop
set -euo pipefail
cd "$(dirname "$0")/.."
docker build -f tests/try/Dockerfile -t dataden-try .
case ${1:-shell} in
  shell)       docker run --rm -it --hostname dataden dataden-try ;;
  screenshots) docker run --rm -v "$PWD/docs:/out" dataden-try bash /home/analyst/dataden/docs/make-screenshots.sh /out ;;
  *) echo "Usage: bash tests/try.sh [shell|screenshots]" >&2; exit 1 ;;
esac
