# shellcheck shell=bash
# `dataden spec`: check and compare AsyncAPI / OpenAPI specs.

spec_usage() {
  cat <<EOF
dataden spec: check and compare API specs

  dataden spec check [FILE...]      validate AsyncAPI and OpenAPI files (default: all in this folder)
  dataden spec diff FILE            what changed in an AsyncAPI file compared with main
  dataden spec diff OLD NEW         compare two AsyncAPI files
      --against REF                 compare with another branch/tag/commit instead of main
      --all                         also list description/example changes

spec diff judges changes from the consumer's side: removed fields, type changes and fields
that are no longer required are breaking. It exits with an error when something is breaking.
EOF
}

spec_kind() {   # prints asyncapi / openapi for a spec file, nothing otherwise
  head -c 8192 "$1" 2>/dev/null | grep -oE '^[[:space:]]*"?(asyncapi|openapi|swagger)"?[[:space:]]*:' | head -n 1 |
    tr -d ' "\t:' | sed 's/swagger/openapi/'
}

cmd_spec() {
  local sub=${1:-help}
  shift || true
  case $sub in
    check) spec_check "$@" ;;
    diff)  spec_diff "$@" ;;
    help|-h|--help) spec_usage ;;
    *) spec_usage; die "Unknown spec command: $sub" ;;
  esac
}

spec_check() {
  local files=() f kind rc failed=0 checked=0
  if [[ $# -gt 0 ]]; then
    files=("$@")
  else
    while IFS= read -r f; do
      [[ -n $(spec_kind "$f") ]] && files+=("$f")
    done < <(find . \( -name node_modules -o -name .git \) -prune -o -type f \( -name '*.yaml' -o -name '*.yml' -o -name '*.json' \) -print | sort)
    [[ ${#files[@]} -gt 0 ]] || die "No AsyncAPI or OpenAPI files found under $(pwd)"
  fi
  step "Checking ${#files[@]} spec file(s)"
  for f in "${files[@]}"; do
    [[ -f $f ]] || { fail "$f: file not found"; failed=$((failed + 1)); continue; }
    kind=$(spec_kind "$f")
    rc=0
    case $kind in
      asyncapi) run_quiet --soft "Validating $f" env SUPPRESS_NO_CONFIG_WARNING=1 asyncapi validate "$f" || rc=$? ;;
      openapi)  run_quiet --soft "Linting $f" vacuum lint "$f" || rc=$? ;;
      *) warn "$f: not an AsyncAPI or OpenAPI file, skipped"; continue ;;
    esac
    checked=$((checked + 1))
    if [[ $rc -eq 0 ]]; then
      ok "$f ($kind)"
    else
      fail "$f ($kind)"
      grep -vE '^[[:space:]]*$|^WARNING: ' "$LAST_OUTPUT" | sed 's/^/        /' | head -n 25
      failed=$((failed + 1))
    fi
  done
  if [[ $failed -gt 0 ]]; then
    fail "$failed of $checked spec(s) have problems"
    return 1
  fi
  ok "All $checked spec(s) valid"
}

# The branch to compare with: origin's default branch, else main or master.
spec_default_ref() {
  local top=$1 ref
  ref=$(git -C "$top" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)
  if [[ -z $ref ]]; then
    for ref in origin/main origin/master main master; do
      git -C "$top" rev-parse -q --verify "$ref^{commit}" >/dev/null && break
      ref=""
    done
  fi
  printf '%s' "$ref"
}

spec_diff() {
  local against="" all=0 args=() old new label tmp="" top rel ref base
  while [[ $# -gt 0 ]]; do
    case $1 in
      --against) against=${2:?--against needs a branch, tag or commit}; shift 2 ;;
      --all) all=1; shift ;;
      -h|--help) spec_usage; return 0 ;;
      *) args+=("$1"); shift ;;
    esac
  done

  if [[ ${#args[@]} -eq 2 ]]; then
    old=${args[0]} new=${args[1]}
    [[ -f $old ]] || die "File not found: $old"
    label="$(basename "$new") vs $(basename "$old")"
  elif [[ ${#args[@]} -eq 1 ]]; then
    new=${args[0]}
    top=$(git -C "$(dirname "$new")" rev-parse --show-toplevel 2>/dev/null) ||
      die "$new is not in a git repo. Compare two files instead: dataden spec diff OLD NEW"
    rel=$(realpath --relative-to="$top" "$new")
    ref=${against:-$(spec_default_ref "$top")}
    [[ -n $ref ]] || die "No main branch found to compare with. Use: dataden spec diff FILE --against REF"
    # Compare with where this branch split off (like a pull request), unless a ref was given explicitly.
    base=$ref
    if [[ -z $against ]]; then base=$(git -C "$top" merge-base HEAD "$ref" 2>/dev/null || echo "$ref"); fi
    if ! git -C "$top" cat-file -e "$base:$rel" 2>/dev/null; then
      info "$rel doesn't exist on $ref yet: it's a new spec, nothing to compare."
      return 0
    fi
    tmp=$(mktemp -d)
    git -C "$top" archive "$base" | tar -x -C "$tmp"   # whole tree, so \$refs to other files still resolve
    old="$tmp/$rel"
    label="$rel vs $ref"
  else
    spec_usage
    die "Give one AsyncAPI file (compared with main) or two files."
  fi
  [[ -f $new ]] || die "File not found: $new"
  [[ $(spec_kind "$new") == asyncapi ]] || die "spec diff works on AsyncAPI files ($new isn't one)."

  if ! run_quiet --soft "Comparing the two versions" env SUPPRESS_NO_CONFIG_WARNING=1 asyncapi diff "$old" "$new" -f json --no-error; then
    [[ -z $tmp ]] || rm -rf "$tmp"
    fail "Couldn't compare: both versions must be valid AsyncAPI of the same major version."
    grep -vE '^[[:space:]]*$|^WARNING: ' "$LAST_OUTPUT" | sed 's/^/      /' | head -n 15
    info "Check each version with: dataden spec check FILE"
    return 2
  fi
  [[ -z $tmp ]] || rm -rf "$tmp"

  local rows
  # Only the JSON object: newer AsyncAPI CLIs print analytics notices before and after it.
  rows=$(sed -n '/^{/,/^}/p' "$LAST_OUTPUT" | jq -r -f "$DATADEN_HOME/lib/spec-diff.jq")
  local version breaking review safe docs
  version=$(awk -F'\t' '$1 == "version" {print $3 " -> " $4}' <<<"$rows")
  breaking=$(grep -c '^breaking' <<<"$rows" || true)
  review=$(grep -c '^review' <<<"$rows" || true)
  safe=$(grep -c '^safe' <<<"$rows" || true)
  docs=$(grep -c '^docs' <<<"$rows" || true)

  step "$label${version:+  (version $version)}"
  if [[ $((breaking + review + safe + docs)) -eq 0 ]]; then
    ok "No changes"
    return 0
  fi
  local width
  width=$(awk -F'\t' '$1 != "version" && length($2) > w {w = length($2)} END {print w + 0}' <<<"$rows")
  local level subject what detail badge
  while IFS=$'\t' read -r level subject what detail; do
    case $level in
      breaking) badge="$C_RED✗ breaking$C_OFF" ;;
      review)   badge="$C_YELLOW! review  $C_OFF" ;;
      safe)     badge="$C_GREEN✓ safe    $C_OFF" ;;
      docs)     [[ $all -eq 1 ]] || continue; badge="  docs    " ;;
      *) continue ;;
    esac
    printf '    %s  %-*s  %s%s\n' "$badge" "$width" "$subject" "$what" "${detail:+: $detail}"
  done <<<"$rows"

  local summary="$breaking breaking, $review to review, $safe safe"
  if [[ $docs -gt 0 ]]; then
    summary+=", $docs description change(s)"
    [[ $all -eq 1 ]] || summary+=" (--all to list)"
  fi
  printf '\n    %s\n' "$summary"
  [[ $breaking -eq 0 ]]
}
