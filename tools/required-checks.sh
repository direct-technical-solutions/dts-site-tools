#!/usr/bin/env bash
# The checks a site's code must pass, and whether a site's main branch makes GitHub wait for them.
# Needs jq. Sourced, never run: by bin/deploy, which refuses a commit whose checks did not pass,
# and by the shared site-plugin-updates.yml, which switches on GitHub's auto-merge only when main
# requires them. Auto-merge waits only for the checks the branch requires, so on a branch that
# requires none it merges at once, while the checks still run (a new site's first Dependabot
# update, 2026-12-02).

# The two jobs of the shared site-check.yml, which GitHub names "<caller's job> / <called job>"
# since the site's check.yml (written by bin/tools-pin) calls it from its job "check" (seen in the
# first site's run). The same for every site.
readonly REQUIRED_CHECKS=("check / check" "check / dev-site")

# Prints each required check the branch does not require, one a line; nothing when it requires
# them all. Reads the branch as GitHub's API gives it (GET repos/{owner}/{repo}/branches/{branch}),
# where branch protection lists its required checks. A ruleset's checks do not appear there, so a
# branch protected only by a ruleset counts as requiring none (the starter's
# docs/GITHUB_SETTINGS.md sets branch protection). Only "contexts" counts, the list of names; the
# list "checks" beside it adds which app reports each. An unprotected branch, one whose protection
# is not enabled, or one whose required checks are switched off, requires none. Fails, naming the
# file, when it does not hold exactly one branch as the API gives one; jq's own message comes
# first.
required_checks_missing_from_branch() {
  local branch_json="$1" branch_required
  branch_required="$(required_checks_of_branch "$branch_json")" || {
    printf 'not a branch as GitHub'"'"'s API gives one: %s\n' "$branch_json" >&2
    return 1
  }
  comm -23 <(printf '%s\n' "${REQUIRED_CHECKS[@]}" | sort) <(printf '%s\n' "$branch_required" | sort -u)
}

# The checks a branch requires, one a line. Read as one slurped array (-s), so a file holding more
# than one document is refused instead of each being read in turn.
required_checks_of_branch() {
  jq -s -r '
    if length != 1 or (.[0] | type) != "object" or (.[0].protected | type) != "boolean"
    then error("not one branch") else .[0] end
    | if .protected and .protection.enabled != false
        and .protection.required_status_checks.enforcement_level != "off"
      then (.protection.required_status_checks.contexts // [])[]
      else empty end' "$1"
}
