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
run "dataden new sales-q4" 2.5
run "clear" 0.2
run "cd sales-q4" 0.3

# Sample data for the demo (created off-screen).
python3 - >data/sales.csv <<'PY'
import random
random.seed(7)
print("date,region,product,amount")
for day in range(1, 366):
    for _ in range(3):
        region = random.choice(["North", "South", "East", "West"])
        product = random.choice(["Basic", "Plus", "Pro"])
        print(f"2026-{(day - 1) // 31 + 1:02d}-{(day - 1) % 28 + 1:02d},{region},{product},{random.randint(20, 400)}")
PY

run "uv run scripts/explore_csv.py data/sales.csv \"select region, sum(amount) from t group by 1\"" 3
prompt
sleep 2
