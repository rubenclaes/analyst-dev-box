#!/usr/bin/env bash
# The scripted terminal session behind docs/demo.gif: real commands, real output,
# typed at human speed. Run through docs/make-demo.py, not directly.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/projects" && cd "$WORK/projects"
unset VIRTUAL_ENV CONDA_PREFIX   # a recorder running inside a venv must not leak into the demo
export UV_NO_PROGRESS=1

dataden() { "$REPO/bin/dataden" "$@"; }

prompt() { printf '\e[38;5;39m%s\e[0m \e[38;5;213m❯\e[0m ' "~${PWD#"$WORK"}"; }
type_cmd() {
  prompt
  sleep 0.5
  local i
  for ((i = 0; i < ${#1}; i++)); do printf '%s' "${1:i:1}"; sleep 0.04; done
  sleep 0.35
  printf '\n'
}
run() { type_cmd "$1"; eval "$1"; sleep "${2:-1.5}"; }

run "dataden logo" 1.2
run "dataden help" 3
prompt
sleep 2
