#!/usr/bin/env bash
# The scripted terminal session behind docs/demo.gif: the real dataden commands, typed at
# human speed. Pulsar answers come from tests/pulsar_mock.py (sample data, no real cluster).
# Run through docs/make-demo.py, not directly.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
PORT=$((20000 + RANDOM % 20000))
python3 "$REPO/tests/pulsar_mock.py" "$PORT" demo-token &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true; rm -rf "$WORK"' EXIT
mkdir -p "$WORK/projects" && cd "$WORK/projects"
export XDG_CONFIG_HOME="$WORK/config" XDG_CACHE_HOME="$WORK/cache"
export PULSAR_ADMIN_URL="http://127.0.0.1:$PORT" PULSAR_TOKEN=demo-token
unset VIRTUAL_ENV CONDA_PREFIX   # a recorder running inside a venv must not leak into the demo
sleep 0.5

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
run "dataden pulsar topics acme/events" 2
run "clear" 0.2
run "dataden pulsar peek acme/events/customers 2" 2.5
run "dataden pulsar stats acme/events/customers" 3
prompt
sleep 2
