#!/usr/bin/env bash
# Tests `dataden spec diff` with the real AsyncAPI CLI in a throwaway git repo.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
DD="$REPO/bin/dataden"
V1="$REPO/tests/specs/diff/orders-v1.asyncapi.yaml"
V2="$REPO/tests/specs/diff/orders-v2.asyncapi.yaml"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
export XDG_CACHE_HOME=$W/cache XDG_CONFIG_HOME=$W/config

fails=0
check() {   # check "description" expected-exit "needle" -- cmd...
  local desc=$1 want=$2 needle=$3; shift 4
  local out rc=0
  out=$("$@" 2>&1) || rc=$?
  if [[ $rc -eq $want ]] && grep -qF -- "$needle" <<<"$out"; then
    echo "  ok   $desc"
  else
    echo "  FAIL $desc (exit $rc, wanted $want; looking for: $needle)"
    sed 's/^/       | /' <<<"$out"
    fails=$((fails + 1))
  fi
}

check "two files: breaking change found"        1 "removed payload field: customer.vatNumber" -- "$DD" spec diff "$V1" "$V2"
check "two files: required split in two"        1 "no longer required: customer" -- "$DD" spec diff "$V1" "$V2"
check "two files: new enum value to review"     1 "new allowed value: payload status: SHIPPED" -- "$DD" spec diff "$V1" "$V2"
check "two files: summary"                      1 "5 breaking, 1 to review, 1 safe" -- "$DD" spec diff "$V1" "$V2"
check "--all lists description changes"         1 "description/examples changed" -- "$DD" spec diff "$V1" "$V2" --all
check "same file: no changes, exit 0"           0 "No changes" -- "$DD" spec diff "$V1" "$V1"

# git mode: main has v1, a feature branch changes it to v2.
cd "$W" && git init -q -b main repo && cd repo
git config user.email ci@example.invalid && git config user.name CI
mkdir specs && cp "$V1" specs/orders.asyncapi.yaml && git add . && git commit -qm v1
git switch -qc feature && cp "$V2" specs/orders.asyncapi.yaml
check "git: uncommitted change vs main"         1 "specs/orders.asyncapi.yaml vs main" -- "$DD" spec diff specs/orders.asyncapi.yaml
git commit -qam v2
check "git: committed change vs main"           1 "channel address changed: orders.v1 -> orders.v2" -- "$DD" spec diff specs/orders.asyncapi.yaml
check "git: --against itself = no changes"      0 "No changes" -- "$DD" spec diff specs/orders.asyncapi.yaml --against HEAD
cp "$V1" specs/new.asyncapi.yaml
check "git: new spec, nothing to compare"       0 "it's a new spec" -- "$DD" spec diff specs/new.asyncapi.yaml
check "outside git: explains two-file mode"     1 "dataden spec diff OLD NEW" -- "$DD" spec diff "$W/cache/../x.yaml"

echo "spec diff tests: $fails failure(s)"
[[ $fails -eq 0 ]]
