#!/usr/bin/env bash
# The scripted terminal session behind docs/screenshot.png: real dataden commands, typed at human speed.
#   1. the welcome screen of the first terminal of the day
#   2. dataden spec check and dataden spec diff on sample specs (real AsyncAPI and vacuum CLIs)
# make-demo.py runs this in a pseudo-terminal and renders the result.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/projects/specs"
cp "$REPO"/tests/specs/diff/orders-v*.asyncapi.yaml "$REPO/tests/specs/valid/customers.openapi.yaml" "$WORK/projects/specs/"
cd "$WORK/projects/specs"
export XDG_CONFIG_HOME="$WORK/config" XDG_CACHE_HOME="$WORK/cache"
unset VIRTUAL_ENV CONDA_PREFIX   # a recorder running inside a venv must not leak into the demo

dataden() { "$REPO/bin/dataden" "$@"; }

prompt() { printf '\e[38;5;39m%s\e[0m \e[38;5;213m❯\e[0m ' "~${PWD#"$WORK"}"; }
type_cmd() {
  prompt
  sleep 0.5
  local i
  for ((i = 0; i < ${#1}; i++)); do printf '%s' "${1:i:1}"; sleep 0.03; done
  sleep 0.35
  printf '\n'
}
run() { type_cmd "$1"; eval "${3:-$1}"; sleep "${2:-1.5}"; }

dataden welcome
run "dataden spec check" 1 "dataden spec check || true"
run "dataden spec diff orders-v1.asyncapi.yaml orders-v2.asyncapi.yaml" 2 \
  "dataden spec diff orders-v1.asyncapi.yaml orders-v2.asyncapi.yaml || true"
prompt
sleep 1
