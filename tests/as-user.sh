#!/usr/bin/env bash
# Second half of container-test.sh: runs as the non-root test user.
set -euxo pipefail
export DATADEN_GIT_NAME="CI Test" DATADEN_GIT_EMAIL="ci@example.invalid"

cd ~/dataden
time ./install.sh --yes | tee /tmp/rerun.log   # bootstrap.sh already installed once: re-runs must work
# An update should be short and calm: a summary, not every package name.
grep -q 'Done in' /tmp/rerun.log
# ...and must not keep the pipe open after it finishes (background sudo keep-alive).
start=$SECONDS; ./install.sh --yes | cat >/dev/null; [[ $((SECONDS - start)) -lt 40 ]]
if grep -E '^Using |^From https://' /tmp/rerun.log; then echo 'update output is too noisy'; exit 1; fi

eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
export PATH="$HOME/.local/bin:$PATH"
dataden doctor
# The logo never prints when output isn't a terminal (scripts, CI, pipes).
[[ -z $(dataden logo) ]]

# Project template: dependencies install and SQL Server driver is visible to Python.
cd /tmp
dataden new demo-analysis
cd demo-analysis
uv run python -c "
import duckdb, pandas, pulsar, pyodbc
assert 'ODBC Driver 18 for SQL Server' in pyodbc.drivers(), pyodbc.drivers()
print('template imports ok')
"
printf 'region,amount\nnorth,10\nsouth,5\nnorth,7\n' >data/sample.csv
uv run scripts/explore_csv.py data/sample.csv
uv run scripts/explore_csv.py data/sample.csv 'select region, sum(amount) from t group by all'
# Starter notebook: the CSV + chart cells must run (SQL cells need a real server, so errors there are allowed).
uv run --with nbconvert jupyter nbconvert --to notebook --execute --allow-errors --output /tmp/executed.ipynb notebooks/01-start-here.ipynb
uv run python - <<'PY'
import json
cells = [c for c in json.load(open("/tmp/executed.ipynb"))["cells"] if c["cell_type"] == "code"]
for c in cells[:3]:
    errors = [o for o in c["outputs"] if o["output_type"] == "error"]
    assert not errors, errors
print("notebook CSV/chart cells ok")
PY
git -C /tmp/demo-analysis ls-files | grep -qx .env && { echo '.env must not be committed'; exit 1; }

# Interactive zsh starts cleanly with the managed config.
zsh -i -c 'echo "zsh ok: $DATADEN_HOME"; type csvsql >/dev/null; csvsql /tmp/demo-analysis/data/sample.csv "select count(*) from t"'

# Tab completion for dataden is registered.
zsh -i -c 'whence -w _dataden && (( $+_comps[dataden] ))'

# Uninstall restores a clean state.
dataden uninstall --yes
[[ ! -L ~/.zshrc ]]
if git config --global --get-all include.path | grep dataden; then echo 'git include not removed'; exit 1; fi
[[ ! -e ~/.local/bin/dataden ]]
echo "uninstall ok"
