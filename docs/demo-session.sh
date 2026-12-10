#!/usr/bin/env bash
# The scripted terminal session behind docs/demo.gif: real dataden commands, typed at human speed.
#   1. the README one-liner (fetched from GitHub) as a dry run, in a throwaway home folder
#   2. dataden spec diff on two versions of a sample AsyncAPI spec (real AsyncAPI CLI)
#   3. dataden pulsar peek against tests/pulsar_mock.py (sample data, no real cluster)
# make-demo.py drives this in a pseudo-terminal and answers the installer's questions.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
PORT=$((20000 + RANDOM % 20000))
python3 "$REPO/tests/pulsar_mock.py" "$PORT" demo-token &
MOCK=$!
trap 'kill $MOCK 2>/dev/null || true; rm -rf "$WORK"' EXIT
mkdir -p "$WORK/home" "$WORK/projects/specs"
cp "$REPO/tests/specs/diff/orders-v1.asyncapi.yaml" "$REPO/tests/specs/diff/orders-v2.asyncapi.yaml" "$WORK/projects/specs/"
cd "$WORK/projects"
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
  for ((i = 0; i < ${#1}; i++)); do printf '%s' "${1:i:1}"; sleep 0.03; done
  sleep 0.35
  printf '\n'
}
run() { type_cmd "$1"; eval "${3:-$1}"; sleep "${2:-1.5}"; }

BOOT="curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash -s -- --dry-run"
# Same command, with a throwaway home folder so the demo never touches a real setup.
run "$BOOT" 3 "HOME=$WORK/home XDG_CONFIG_HOME= XDG_CACHE_HOME= bash -c '$BOOT'"
run "clear" 0.2
run "cd specs" 0.3
run "dataden spec diff orders-v1.asyncapi.yaml orders-v2.asyncapi.yaml" 3.5 \
  "dataden spec diff orders-v1.asyncapi.yaml orders-v2.asyncapi.yaml || true"
run "clear" 0.2
run "dataden pulsar peek acme/events/customers 2" 3
prompt
sleep 2
