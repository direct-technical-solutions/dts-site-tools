#!/usr/bin/env bash
# Tests what tools/required-checks.sh reads from a branch as GitHub's API gives it (GET
# repos/{owner}/{repo}/branches/main), run by the tools' self-check every time: which of the
# site's required checks a branch does not require, and a refusal of anything that is not a
# branch. The branches have the shape GitHub gave on 2026-12-02, read both with a user's login and
# with a workflow token holding the plugin-updates job's permissions (contents: write,
# pull-requests: write, no admin). Needs bash and jq.
set -Euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly HERE
WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=tools/required-checks.sh
source "$HERE/../../../tools/required-checks.sh"

log() { printf '%s [required-checks tests] %s\n' "$(date +%H:%M:%S)" "$*" >&2; }

# Written out, not read from REQUIRED_CHECKS: the names are what every site's check workflow
# reports, so changing them by accident must fail here.
readonly CHECK="check / check"
readonly DEV_SITE_CHECK="check / dev-site"
readonly BOTH_MISSING="$CHECK
$DEV_SITE_CHECK"

# A branch as GitHub's API gives it: protected or not, its required checks' enforcement, and the
# names it requires (each also under "checks", as GitHub lists them with the app that reports them).
write_branch() {
  local branch_json="$1" protected="$2" enforcement="$3"
  shift 3
  jq -n --argjson protected "$protected" --arg enforcement "$enforcement" '
    $ARGS.positional as $contexts
    | {name: "main", protected: $protected, protection: {enabled: $protected,
        required_status_checks: {enforcement_level: $enforcement, contexts: $contexts,
          checks: [$contexts[] | {context: ., app_id: 15368}]}}}' --args "$@" >"$branch_json"
}

write_examples() {
  write_branch "$WORK/both.json" true everyone "$CHECK" "$DEV_SITE_CHECK"
  write_branch "$WORK/both-and-another.json" true everyone "$CHECK" "$DEV_SITE_CHECK" "another"
  write_branch "$WORK/one.json" true everyone "$CHECK"
  write_branch "$WORK/unprotected.json" false off
  # Not what GitHub gives for an unprotected branch, but it keeps "protected" deciding on its own:
  # everything else here says both are required.
  write_branch "$WORK/unprotected-listing-both.json" false everyone "$CHECK" "$DEV_SITE_CHECK"
  jq '.protection.enabled = true' "$WORK/unprotected-listing-both.json" >"$WORK/unprotected-listing-both.tmp" &&
    mv "$WORK/unprotected-listing-both.tmp" "$WORK/unprotected-listing-both.json"
  write_branch "$WORK/switched-off.json" true off "$CHECK" "$DEV_SITE_CHECK"
  write_branch "$WORK/non-admins.json" true non_admins "$CHECK" "$DEV_SITE_CHECK"
  jq '.protection.enabled = false' "$WORK/both.json" >"$WORK/not-enabled.json"
  # Only "contexts" counts: here it lists one check while "checks" lists both.
  jq '.protection.required_status_checks.contexts = [$check]' --arg check "$CHECK" "$WORK/both.json" >"$WORK/contexts-differ.json"
  printf '{"name": "main", "protected": true}\n' >"$WORK/no-protection.json"
  cat "$WORK/unprotected.json" "$WORK/both.json" >"$WORK/two-documents.json"
  : >"$WORK/empty.json"
  printf 'not JSON\n' >"$WORK/not-json.json"
  printf '{"message": "Not Found", "status": "404"}\n' >"$WORK/not-found.json"
}

CASES_RUN=0
CASE_FAILURES=0

# Runs one expect_* case and counts it, so the summary counts every case there is.
run_case() {
  CASES_RUN=$((CASES_RUN + 1))
  "$@" || CASE_FAILURES=$((CASE_FAILURES + 1))
}

expect_missing() {
  local case_name="$1" branch_json="$2" expected="$3" actual
  actual="$(required_checks_missing_from_branch "$branch_json" 2>/dev/null)" ||
    { log "FAIL  $case_name: refused as not a branch"; return 1; }
  [[ "$actual" == "$expected" ]] ||
    { log "FAIL  $case_name: missing \"$actual\", expected \"$expected\""; return 1; }
  log "ok    $case_name"
}

# Refused with a non-zero status, and the refusal names the file.
expect_refused() {
  local case_name="$1" branch_json="$2" refusal
  if refusal="$(required_checks_missing_from_branch "$branch_json" 2>&1 >/dev/null)"; then
    log "FAIL  $case_name: accepted as a branch"; return 1
  fi
  [[ "$refusal" == *"$branch_json"* ]] ||
    { log "FAIL  $case_name: the refusal does not name $branch_json"; return 1; }
  log "ok    $case_name"
}

main() {
  write_examples
  run_case expect_missing "both required: nothing missing" "$WORK/both.json" ""
  run_case expect_missing "both and another required: nothing missing" "$WORK/both-and-another.json" ""
  run_case expect_missing "both required, admins exempt: nothing missing" "$WORK/non-admins.json" ""
  run_case expect_missing "one required: the other missing" "$WORK/one.json" "$DEV_SITE_CHECK"
  run_case expect_missing "contexts lists one, checks both: the other missing" "$WORK/contexts-differ.json" "$DEV_SITE_CHECK"
  run_case expect_missing "unprotected: both missing" "$WORK/unprotected.json" "$BOTH_MISSING"
  run_case expect_missing "unprotected, though both are listed: both missing" "$WORK/unprotected-listing-both.json" "$BOTH_MISSING"
  run_case expect_missing "protection not enabled: both missing" "$WORK/not-enabled.json" "$BOTH_MISSING"
  run_case expect_missing "required checks switched off: both missing" "$WORK/switched-off.json" "$BOTH_MISSING"
  run_case expect_missing "protected without a protection field: both missing" "$WORK/no-protection.json" "$BOTH_MISSING"
  run_case expect_refused "two documents: refused" "$WORK/two-documents.json"
  run_case expect_refused "empty file: refused" "$WORK/empty.json"
  run_case expect_refused "not JSON: refused" "$WORK/not-json.json"
  run_case expect_refused "GitHub's error instead of a branch: refused" "$WORK/not-found.json"
  run_case expect_refused "no such file: refused" "$WORK/no-such.json"
  log "$((CASES_RUN - CASE_FAILURES)) of $CASES_RUN passed"
  [[ "$CASE_FAILURES" -eq 0 ]]
}

main "$@"
