#!/usr/bin/env bash
# Second half of container-test.sh: runs as the non-root test user.
set -euxo pipefail
export DATADEN_GIT_NAME="CI Test" DATADEN_GIT_EMAIL="ci@example.invalid"

cd ~/dataden
time ./install.sh --yes | tee /tmp/rerun.log   # bootstrap.sh already installed once: re-runs must work
# An update should be short and calm: a summary, not every package name.
grep -q 'Up to date (took' /tmp/rerun.log
grep -q '\[1/' /tmp/rerun.log                     # numbered stages
# --dry-run asks nothing (with --yes), shows the plan and changes nothing.
./install.sh --dry-run --yes | tee /tmp/dry.log
grep -q 'Plan (dry run: nothing was changed)' /tmp/dry.log
# ...and must not keep the pipe open after it finishes (background sudo keep-alive).
start=$SECONDS; ./install.sh --yes | cat >/dev/null; [[ $((SECONDS - start)) -lt 40 ]]
if grep -E '^Using |^From https://' /tmp/rerun.log; then echo 'update output is too noisy'; exit 1; fi
if grep -qF $'\e[?25l' /tmp/rerun.log; then echo 'spinner drawn into a pipe'; exit 1; fi

eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
export PATH="$HOME/.local/bin:$PATH"
dataden doctor
# The logo never prints when output isn't a terminal (scripts, CI, pipes).
[[ -z $(dataden logo) ]]
[[ -z $(dataden welcome) ]]

# Python environments work without installing packages into system Python.
venv_dir=$(mktemp -d)
trap 'rm -rf "$venv_dir"' EXIT
/usr/bin/python3 -m venv "$venv_dir/venv"
"$venv_dir/venv/bin/python" -c 'import csv, json, sqlite3'
UV_CACHE_DIR="$venv_dir/cache" uv venv --offline --python /usr/bin/python3 "$venv_dir/uv-venv"
"$venv_dir/uv-venv/bin/python" -c 'import csv, json, sqlite3'
rm -rf "$venv_dir"
trap - EXIT

# API specs, with the real asyncapi and vacuum CLIs: valid ones pass, broken ones fail.
(cd ~/dataden/tests/specs/valid && dataden spec check)
if dataden spec check ~/dataden/tests/specs/broken/orders.openapi.yaml; then echo 'broken spec passed'; exit 1; fi
bash ~/dataden/tests/spec-diff-test.sh

# Interactive zsh starts cleanly with the managed config.
zsh -i -c 'echo "zsh ok: $DATADEN_HOME"; type csv >/dev/null'

# Tab completion for dataden is registered.
zsh -i -c 'whence -w _dataden && (( $+_comps[dataden] ))'

# Uninstall restores a clean state.
dataden uninstall --yes
[[ ! -L ~/.zshrc ]]
if git config --global --get-all include.path | grep dataden; then echo 'git include not removed'; exit 1; fi
[[ ! -e ~/.local/bin/dataden ]]
echo "uninstall ok"
