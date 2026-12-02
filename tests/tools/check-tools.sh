#!/usr/bin/env bash
# The tools' self-check: every check of the tools themselves, as opposed to the
# site they work on. The tools' own tests (tests/tools/*), the checks' refusals tried on known bad
# examples, the explanation of site.json's fields, the tools' PHP (the dev site's must-use plugins),
# their scripts (ShellCheck), their browser tests' types, the shared workflows with the site's
# callers (actionlint, and the install commands' Composer image), and the audits of the packages
# they bring. Needs no site: it reads only the tools' own folder, so it runs in the tools' own
# repository; a site's bin/check runs it too while the tools are the site's own (this layout until
# the site installs them through Composer). Only Docker and jq are needed on the host. Every check
# runs even after a failure; the exit status is 1 if any check failed.
set -Euo pipefail

TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly TOOLS_DIR
# No site is read here: the libraries below take the site's folder from PROJECT_DIR when they are
# loaded, so it names the tools' own folder, and every check passes its files explicitly.
PROJECT_DIR="$TOOLS_DIR"
readonly PROJECT_DIR
unset SITE_DIR
readonly CHECK_LOG_NAME="check-tools"
# The download caches, shared by every run of the self-check on this computer; a site's own caches
# are named from its slug (load_site_volume_names), which the tools do not have.
readonly COMPOSER_CACHE_VOLUME="site-tools_composer_cache"
readonly NPM_CACHE_VOLUME="site-tools_npm_cache"
# shellcheck source=tools/versions.sh
source "$TOOLS_DIR/tools/versions.sh"
# shellcheck source=tools/check-lib.sh
source "$TOOLS_DIR/tools/check-lib.sh"
# shellcheck source=tools/site-settings.sh
source "$TOOLS_DIR/tools/site-settings.sh"
# shellcheck source=tools/site-packages.sh
source "$TOOLS_DIR/tools/site-packages.sh"
# shellcheck source=tools/tools-pin.sh
source "$TOOLS_DIR/tools/tools-pin.sh"

# The broken examples the site.json checks must keep refusing (tests/tools/site-settings/), each
# with the field it breaks, which the refusal must name; the wording around it may change. So a
# check that refuses for the wrong field, or accepts everything after a later edit, fails too.
readonly SITE_SETTINGS_EXAMPLES_DIR="$TOOLS_DIR/tests/tools/site-settings"
readonly SITE_SETTINGS_BAD_EXAMPLES=(
  'missing-field.json|devSiteTitle'
  'unknown-field.json|testPages[0].adress'
  'wrong-type.json|testPages[0].isInMenu'
  'bad-slug.json|slug'
  'bad-local-plugin.json|localPlugins[0]'
  'deploy-missing-live.json|deploy.live'
  'deploy-http-address.json|deploy.live.address'
  'deploy-address-with-path.json|deploy.staging.address'
  'deploy-unknown-page-cache.json|deploy.pageCache'
  'deploy-bad-ssh-host.json|deploy.live.sshHost'
  'deploy-login-in-address.json|deploy.live.address'
  'deploy-same-ssh-host.json|deploy.staging.sshHost'
  'deploy-same-address.json|deploy.staging.address'
)
readonly SITE_SETTINGS_BAD_EXPLANATIONS=(
  'explanation-missing-field.md|theme'
  'explanation-stale-field.md|logoFile'
)
# The same for a theme's site-facts.json (tests/tools/site-facts/):
# each example is the valid one with one mistake, which the refusal must name.
readonly SITE_FACTS_EXAMPLES_DIR="$TOOLS_DIR/tests/tools/site-facts"
readonly SITE_FACTS_BAD_EXAMPLES=(
  'missing-field.json|areasServed'
  'unknown-field.json|oldAddresses[0].form'
  'wrong-type.json|areasServed.towns'
  'missing-reason.json|outsideSources[0].reason'
  'bad-old-address.json|oldAddresses[0].from'
  'bad-directive.json|outsideSources[0].directive'
  'bad-source.json|outsideSources[0].source'
  'no-organization.json|organizationTypes.types'
  'duplicate-old-address.json|oldAddresses[1].from'
)
# The same for bin/dev-site's own refusals (tests/tools/dev-site/), which run before it changes
# anything: each broken example must be refused naming what it breaks, each good one accepted.
readonly DEV_SITE_EXAMPLES_DIR="$TOOLS_DIR/tests/tools/dev-site"
# The commands only the tools repository uses, never installed into a site: bin/tools-update
# updates the tools' own lock files, while a site gets tools updates through Dependabot.
readonly TOOLS_ONLY_COMMANDS=(tools-update)

# The tools' PHP checkers: the installed checkers, their settings for the tools' own PHP
# (tools/php-check/) and the must-use plugins they check, all read-only.
in_tools_php_check() {
  docker run --rm -w /app \
    -v "$TOOLS_DIR/vendor:/app/vendor:ro" \
    -v "$TOOLS_DIR/tools/php-check:/app/tools/php-check:ro" \
    -v "$TOOLS_DIR/config/dev-mu-plugins:/app/config/dev-mu-plugins:ro" \
    "$COMPOSER_IMAGE" "$@"
}

# Every script in bin/ can be started by its name, as the documentation shows it. A script
# committed without that permission still passes its tests, which start it with bash (as
# bin/deploy once was).
scripts_can_be_run() {
  local script missing=0
  for script in "$TOOLS_DIR"/bin/*; do
    [[ -f "$script" && ! -x "$script" ]] || continue
    log "${script#"$TOOLS_DIR"/} cannot be run by its name: it lacks the permission (chmod +x, committed)"
    missing=1
  done
  return "$missing"
}

# Composer copies into a site's bin/ only the commands composer.json lists under "bin", so a
# command left out exists here and is missing in every site (as bin/tools-pin once was). Every
# script in bin/ is listed, apart from the tools repository's own commands, and every listed
# command exists.
commands_listed_for_composer() {
  local differences
  differences="$(diff <(find "$TOOLS_DIR/bin" -maxdepth 1 -type f -printf 'bin/%f\n' |
    grep -vxF -f <(printf 'bin/%s\n' "${TOOLS_ONLY_COMMANDS[@]}") | sort) \
    <(jq -r '.bin[]' "$TOOLS_DIR/composer.json" | sort))"
  [[ -z "$differences" ]] && return 0
  log "bin/ and composer.json's \"bin\" disagree (< only in bin/, > only in composer.json):"
  printf '%s\n' "$differences" | grep '^[<>]' | sed 's/^/    /' >&2
  return 1
}

# Every field is explained in tools/site-settings.md, and nothing else is.
site_json_fields_explained() {
  local differences
  differences="$(site_settings_explanation_differences "$SITE_SETTINGS_EXPLANATION")"
  [[ -z "$differences" ]] && return 0
  log "tools/site-settings.md and tools/site-settings.jq disagree:"
  printf '%s\n' "$differences" | sed 's/^/    /' >&2
  return 1
}

# The site.json checks, tried on known examples: the valid one accepted, text that is not JSON
# refused, and each broken one refused with the problem it was made to show.
site_json_checks_refuse_bad_examples() {
  local failed=0 example
  expect_settings_accepted "valid.json" || failed=1
  expect_settings_not_json "not-json.json" || failed=1
  for example in "${SITE_SETTINGS_BAD_EXAMPLES[@]}"; do
    expect_settings_problem "${example%%|*}" "${example#*|}" || failed=1
  done
  for example in "${SITE_SETTINGS_BAD_EXPLANATIONS[@]}"; do
    expect_explanation_difference "${example%%|*}" "${example#*|}" || failed=1
  done
  return "$failed"
}

expect_settings_accepted() {
  local example="$1" problems
  problems="$(site_settings_problems "$SITE_SETTINGS_EXAMPLES_DIR/$example")" && [[ -z "$problems" ]] && return 0
  log "the valid example $example was refused: $problems"
  return 1
}

expect_settings_not_json() {
  local example="$1"
  site_settings_problems "$SITE_SETTINGS_EXAMPLES_DIR/$example" >/dev/null 2>&1 || return 0
  log "$example is not JSON, but was read as JSON"
  return 1
}

# A problem line starts with the field it is about, then a colon; the rest is wording.
expect_settings_problem() {
  local example="$1" broken_field="$2" problems
  problems="$(site_settings_problems "$SITE_SETTINGS_EXAMPLES_DIR/$example" 2>&1)"
  cut -d: -f1 <<<"$problems" | grep -qxF -- "$broken_field" && return 0
  log "$example should be refused naming $broken_field; reported: ${problems:-(nothing)}"
  return 1
}

# The site-facts.json check, tried on known examples the same way: the valid one accepted, text
# that is not JSON refused, each broken one refused naming the field it was made to break.
site_facts_checks_refuse_bad_examples() {
  local failed=0 example problems
  if ! problems="$(site_facts_problems "$SITE_FACTS_EXAMPLES_DIR/valid.json")" || [[ -n "$problems" ]]; then
    log "the valid example site-facts valid.json was refused: $problems"
    failed=1
  fi
  site_facts_problems "$SITE_FACTS_EXAMPLES_DIR/not-json.json" >/dev/null 2>&1 &&
    { log "site-facts not-json.json is not JSON, but was read as JSON"; failed=1; }
  for example in "${SITE_FACTS_BAD_EXAMPLES[@]}"; do
    expect_facts_problem "${example%%|*}" "${example#*|}" || failed=1
  done
  return "$failed"
}

expect_facts_problem() {
  local example="$1" broken_field="$2" problems
  problems="$(site_facts_problems "$SITE_FACTS_EXAMPLES_DIR/$example" 2>&1)"
  cut -d: -f1 <<<"$problems" | grep -qxF -- "$broken_field" && return 0
  log "site-facts $example should be refused naming $broken_field; reported: ${problems:-(nothing)}"
  return 1
}

# A difference line ends with the field it is about, after a colon.
expect_explanation_difference() {
  local example="$1" broken_field="$2" differences
  differences="$(site_settings_explanation_differences "$SITE_SETTINGS_EXAMPLES_DIR/$example")"
  awk -F': ' '{ print $NF }' <<<"$differences" | grep -qxF -- "$broken_field" && return 0
  log "$example should show a difference naming $broken_field; reported: ${differences:-(nothing)}"
  return 1
}

# bin/dev-site's refusals, and the site packages' rules, tried on known examples
# (tests/tools/dev-site/): an update that changes more than WordPress.org plugins (it may not merge
# itself), a download from outside WordPress.org, a theme with no folder, a test page without its
# content file, a plugin it cannot install, and the contact form without its plugin or without
# its mail file are each refused, naming what is wrong; the good examples are accepted.
dev_site_refusals_refuse_bad_examples() {
  local failed=0
  site_folder_refusals_refuse_bad_examples || failed=1
  site_package_refusals_refuse_bad_examples || failed=1
  return "$failed"
}

# site.json's folders and pages: the theme, the site's own plugins and the test pages' content.
site_folder_refusals_refuse_bad_examples() {
  local examples="$DEV_SITE_EXAMPLES_DIR" valid="$SITE_SETTINGS_EXAMPLES_DIR/valid.json" failed=0
  expect_refusal "missing-theme.json" "theme" \
    "$(site_settings_theme_problem "$examples/missing-theme.json" "$examples/themes")" || failed=1
  expect_refusal "missing-local-plugin.json" "no-such-plugin" \
    "$(site_settings_missing_local_plugins "$examples/missing-local-plugin.json" "$examples/plugins")" || failed=1
  expect_refusal "missing-test-page.json" "no-such-page" \
    "$(site_settings_missing_test_pages "$examples/missing-test-page.json" "$examples/dev-content")" || failed=1
  expect_acceptance "the valid example's folders and pages" \
    "$(site_settings_theme_problem "$valid" "$examples/themes")$(site_settings_missing_local_plugins "$valid" "$examples/plugins")$(site_settings_missing_test_pages "$valid" "$examples/dev-content")" || failed=1
  return "$failed"
}

# site-packages/'s lock file: what may merge itself, where downloads come from, what can be installed.
site_package_refusals_refuse_bad_examples() {
  local examples="$DEV_SITE_EXAMPLES_DIR" good="$DEV_SITE_EXAMPLES_DIR/lock-with-form-plugin.json" failed=0
  expect_refusal "lock-plugin-and-tool-update.json" "composer/installers" \
    "$(site_packages_not_plugins_only "$good" "$examples/lock-plugin-and-tool-update.json")" || failed=1
  # Dependabot's own Composer drops bookkeeping such as "published-time" (seen on #80): not a change.
  expect_acceptance "lock-plugin-update.json" \
    "$(site_packages_not_plugins_only "$good" "$examples/lock-plugin-update.json")" || failed=1
  expect_refusal "lock-with-foreign-download.json" "wpackagist-plugin/example-plugin" \
    "$(site_packages_download_problems "$examples/lock-with-foreign-download.json")" || failed=1
  expect_refusal "lock-with-other-plugin.json" "example-vendor/other-plugin" \
    "$(site_packages_unsupported_plugins "$examples/lock-with-other-plugin.json")" || failed=1
  expect_refusal "lock-without-form-plugin.json" "$FORM_PLUGIN_PACKAGE" \
    "$(site_packages_contact_form_problem "$examples/contact-form.txt" "$examples/lock-without-form-plugin.json")" || failed=1
  expect_acceptance "lock-with-form-plugin.json" \
    "$(site_packages_unsupported_plugins "$good")$(site_packages_contact_form_problem "$examples/contact-form.txt" "$good")$(site_packages_download_problems "$good")" || failed=1
  expect_refusal "contact-form.txt without its mail file" "config/contact-form-mail.json" \
    "$(site_packages_contact_form_files_problem "$examples/contact-form.txt" \
      "$examples/contact-form-mail.json" "$examples/contact-form-messages.json")" || failed=1
  expect_acceptance "complete-form/, all three of the form's files" \
    "$(site_packages_contact_form_files_problem "$examples/complete-form/contact-form.txt" \
      "$examples/complete-form/contact-form-mail.json" "$examples/complete-form/contact-form-messages.json")" || failed=1
  dts_plugin_refusals_refuse_bad_examples || failed=1
  return "$failed"
}

# DTS's own plugins: only GitHub's archive of the release commit, from the
# plugin's own repository in DTS's organization, at a pin its download's header agrees with, one
# plugin per folder.
dts_plugin_refusals_refuse_bad_examples() {
  local examples="$DEV_SITE_EXAMPLES_DIR" good="$DEV_SITE_EXAMPLES_DIR/lock-with-dts-plugin.json" failed=0
  local download="$DEV_SITE_EXAMPLES_DIR/downloads/example-release" name="dts/example-release"
  expect_refusal "lock-with-dts-other-commit.json" "$name" \
    "$(site_packages_download_problems "$examples/lock-with-dts-other-commit.json")" || failed=1
  expect_refusal "lock-with-dts-foreign-source.json" "$name" \
    "$(site_packages_download_problems "$examples/lock-with-dts-foreign-source.json")" || failed=1
  expect_refusal "lock-with-dts-branch.json" "$name" \
    "$(site_packages_download_problems "$examples/lock-with-dts-branch.json")" || failed=1
  expect_refusal "lock-with-folder-clash.json" "example-release" \
    "$(site_packages_unsupported_plugins "$examples/lock-with-folder-clash.json")" || failed=1
  expect_refusal "lock-with-dts-plugin.json with localPlugins example-release" "example-release" \
    "$(site_packages_local_plugin_clashes "$good" other-plugin example-release)" || failed=1
  expect_refusal "lock-with-dts-other-version.json" "example-release" \
    "$(site_packages_header_version_problem "$examples/lock-with-dts-other-version.json" "$download" example-release)" || failed=1
  expect_acceptance "lock-with-dts-plugin.json" \
    "$(site_packages_unsupported_plugins "$good")$(site_packages_download_problems "$good")$(site_packages_local_plugin_clashes "$good" other-plugin)$(site_packages_header_version_problem "$good" "$download" example-release)" || failed=1
  dts_shared_code_refusals_refuse_bad_examples || failed=1
  return "$failed"
}

# A downloaded DTS plugin is checked by the site against its own names, and for the header that
# keeps WordPress.org from updating it: a release naming the site, matched
# whatever its case, and one without the header are refused, naming the plugin; the plain one is
# accepted.
dts_shared_code_refusals_refuse_bad_examples() {
  local names="$DEV_SITE_EXAMPLES_DIR/shared-code-names.json" downloads="$DEV_SITE_EXAMPLES_DIR/downloads" failed=0
  expect_refusal "downloads/names-a-site" "names-a-site" \
    "$(site_packages_dts_shared_code_problems "$names" "$downloads/names-a-site" names-a-site)" || failed=1
  expect_refusal "downloads/updatable" "updatable" \
    "$(site_packages_dts_shared_code_problems "$names" "$downloads/updatable" updatable)" || failed=1
  expect_acceptance "downloads/example-release" \
    "$(site_packages_dts_shared_code_problems "$names" "$downloads/example-release" example-release)" || failed=1
  return "$failed"
}

# A refusal line starts with what it is about, then a colon.
expect_refusal() {
  local example="$1" expected="$2" problems="$3"
  cut -d: -f1 <<<"$problems" | grep -qxF -- "$expected" && return 0
  log "$example should be refused naming $expected; reported: ${problems:-(nothing)}"
  return 1
}

expect_acceptance() {
  local example="$1" problems="$2"
  [[ -z "$problems" ]] && return 0
  log "$example should be accepted; reported: $problems"
  return 1
}

# The Playwright image and the @playwright/test package must be the same version, or the
# tests run against browsers the test runner was not built for.
playwright_versions_match() {
  local package_version
  package_version="$(sed -nE 's/.*"@playwright\/test": "([^"]+)".*/\1/p' "$TOOLS_DIR/tests/e2e/package.json")"
  [[ "$package_version" == "$PLAYWRIGHT_VERSION" ]] && return 0
  log "tests/e2e/package.json has @playwright/test ${package_version:-(none)}; tools/versions.sh has $PLAYWRIGHT_VERSION"
  return 1
}

# Every copy of the tools' install command (the shared workflows install the tools before any of
# their files exist, so the command is written out in each, and in the README for a fresh clone)
# names the Composer image tools/versions.sh pins, so raising it there cannot leave one behind.
install_commands_use_pinned_composer() {
  local stale
  stale="$(grep -nE 'composer:[0-9]' "$TOOLS_DIR"/.github/workflows/site-*.yml "$TOOLS_DIR/.github/workflows/plugin-check.yml" "$TOOLS_DIR/README.md" |
    grep -vF "$COMPOSER_IMAGE composer install" || true)"
  [[ -z "$stale" ]] && return 0
  log "install commands not on tools/versions.sh's $COMPOSER_IMAGE:"
  printf '%s\n' "${stale//"$TOOLS_DIR"\//}" | sed 's/^/    /' >&2
  return 1
}

# The tools' own workflows, and the site's callers as bin/tools-pin writes them, checked before they
# are pushed: a broken workflow would otherwise show only as a failed run in a site. actionlint
# works offline, so it cannot open a workflow called by its GitHub address, and a caller's inputs
# and permissions would go unchecked against the shared workflow (tried 2026-11-24: a misspelled
# input passed). So the callers are checked in a copy of the workflows folder where each calls its
# shared workflow by a local path, which actionlint follows once it finds the repository's root,
# a .git folder.
actionlint_tools_workflows() {
  local work status=0
  work="$(mktemp -d)"
  write_workflows_with_local_callers "$work" || status=1
  if [[ "$status" -eq 0 ]]; then
    docker run --rm -w /repo -v "$work:/repo:ro" "$ACTIONLINT_IMAGE" -color || status=1
  fi
  rm -rf "$work"
  return "$status"
}

# The tools' workflows, beside the callers (named site-caller-*.yml and plugin-caller-*.yml)
# written with a stand-in commit whose GitHub address is then replaced by the local path; fails,
# naming the caller, if one is left calling an address, since actionlint would then pass it
# without checking it.
write_workflows_with_local_callers() {
  local work="$1" caller left_calling_address
  mkdir -p "$work/.git" "$work/.github/workflows"
  cp "$TOOLS_DIR"/.github/workflows/*.yml "$work/.github/workflows/"
  write_local_callers "$work" site "$SITE_WORKFLOW_TEMPLATES_DIR"
  write_local_callers "$work" plugin "$PLUGIN_WORKFLOW_TEMPLATES_DIR"
  # mktemp's folder is private; actionlint's image runs as a user of its own, which must read it.
  chmod -R a+rX "$work"
  left_calling_address="$(grep -l 'uses: direct-technical-solutions/' "$work"/.github/workflows/*-caller-*.yml || true)"
  [[ -z "$left_calling_address" ]] && return 0
  log "callers still calling by address, which actionlint would not check: $(xargs -n1 basename <<<"$left_calling_address" | paste -sd ' ')"
  return 1
}

# One kind of repository's callers, as bin/tools-pin writes them, each rewritten to call its
# shared workflow by local path, as <kind>-caller-<name>.yml.
write_local_callers() {
  local work="$1" kind="$2" templates_dir="$3" caller
  mkdir -p "$work/callers-$kind"
  tools_pin_write "$templates_dir" "$work/callers-$kind" 0123456789abcdef0123456789abcdef01234567 v0.0.0
  for caller in "$work/callers-$kind"/*.yml; do
    sed -E 's#uses: direct-technical-solutions/dts-site-tools/(\.github/workflows/[a-z-]+\.yml)@[0-9a-f]{40} \# .*$#uses: ./\1#' \
      "$caller" >"$work/.github/workflows/$kind-caller-$(basename "$caller")"
  done
  rm -r "$work/callers-$kind"
}

# The tools' own scripts: the commands, the scenario checks (in their groups' folders) and the
# tools' tests with their stand-in commands, which have no extension.
# -x follows each script's `source` of the tools' libraries; the tools' folder is the source path.
shellcheck_tools_scripts() {
  local script scenario_scripts tool_test_scripts scripts=()
  mapfile -t scenario_scripts < <(find "$TOOLS_DIR/tests/scenario" -name '*.sh' -type f | sort)
  mapfile -t tool_test_scripts < <(find "$TOOLS_DIR/tests/tools" -type f \( -name '*.sh' -o -path '*/fakes/*' \) | sort)
  for script in "$TOOLS_DIR"/bin/* "${scenario_scripts[@]}" "${tool_test_scripts[@]}"; do
    scripts+=("/src/${script#"$TOOLS_DIR"/}")
  done
  docker run --rm -w /src \
    -v "$TOOLS_DIR/bin:/src/bin:ro" -v "$TOOLS_DIR/tests:/src/tests:ro" \
    -v "$TOOLS_DIR/tools:/src/tools:ro" \
    "$SHELLCHECK_IMAGE" --severity=style -x --source-path=/src "${scripts[@]}"
}

# Each of the tools' tests on known situations, against stand-ins; nothing goes over the network.
# The versions check's alerts, the debug log rule on sample lines, the
# routines' and status sheet's checks, the page check, bin/deploy's checks,
# the design-token check, the theme's
# component checks, the dev-site
# guard, how the tools find the site with the tools apart, the site's own plugins with or
# without plugins/, and a DTS plugin's file rules and
# bin/plugin-check's arguments.
tools_test() {
  bash "$TOOLS_DIR/tests/tools/$1/run.sh"
}

run_dependency_checks() {
  run_check "Install the PHP checkers (composer.lock)" in_composer_of "$TOOLS_DIR" composer install --no-interaction --no-progress
  # --no-check-all: the checkers are required at exact versions on purpose, since a site's
  # Composer ignores this lock file and only exact versions give every site the tested set;
  # every other warning still fails under --strict.
  run_check "Composer validation" in_composer_of "$TOOLS_DIR" composer validate --strict --no-check-publish --no-check-all
  run_check "Composer security audit" in_composer_of "$TOOLS_DIR" composer audit --no-interaction
  run_check "npm security audit (browser tests)" npm_audit tests/e2e
  run_check "npm security audit (CSS linter)" npm_audit tools/css-lint
  run_check "npm security audit (the scripts' checker)" npm_audit tools/js-check
}

run_rule_checks() {
  run_check "WordPress Coding Standards (the dev site's must-use plugins)" in_tools_php_check \
    php "$PHPCS_ENTRY" --standard=tools/php-check/phpcs.xml.dist
  run_check "Static analysis (the dev site's must-use plugins)" in_tools_php_check \
    php "$PHPSTAN_ENTRY" analyse -c tools/php-check/phpstan.neon.dist --no-progress --memory-limit=1G
  run_check "Every script in bin/ can be run" scripts_can_be_run
  run_check "Every site command is installed by Composer (composer.json's bin)" commands_listed_for_composer
  run_check "site.json's fields are explained" site_json_fields_explained
  run_check "The site.json checks refuse bad examples" site_json_checks_refuse_bad_examples
  run_check "The site-facts.json check refuses bad examples" site_facts_checks_refuse_bad_examples
  run_check "bin/dev-site's refusals refuse bad examples" dev_site_refusals_refuse_bad_examples
  run_check "Playwright versions match" playwright_versions_match
  run_check "The install commands use the pinned Composer image" install_commands_use_pinned_composer
  run_check "GitHub workflows (actionlint): the tools' own, the site's and the plugin's callers" actionlint_tools_workflows
}

run_tools_tests() {
  run_check "The versions check's alerts" tools_test versions-check
  run_check "The debug log rule on known lines" tools_test debug-log
  run_check "The routines' link check refuses bad examples" tools_test routines
  run_check "The status sheet's check refuses bad examples" tools_test status-sheet
  run_check "The page check on known situations" tools_test site-check
  run_check "The deploy's checks on known situations" tools_test deploy
  run_check "The token check refuses bad examples" tools_test theme-tokens
  run_check "The theme's component checks refuse bad examples" tools_test theme-components
  run_check "The dev-site guard on known examples" tools_test dev-site-guard
  run_check "The tools find the site with the tools apart" tools_test paths
  run_check "The site's own plugins found, with or without plugins/" tools_test site-plugins
  run_check "The tests left out for a site, with and without a contact form" tools_test left-out-tests
  run_check "Each site's own downloaded plugins read (SITE_DIR)" tools_test site-packages-dir
  run_check "The workflows' pin on known examples" tools_test tools-pin
  run_check "The required checks read from a branch, on known examples" tools_test required-checks
  run_check "The plugin checks' rules on known examples" tools_test plugin-check
  run_check "The tools' lock-file update, with no site" tools_test tools-update
}

main() {
  require_jq
  run_dependency_checks
  run_rule_checks
  run_tools_tests
  run_check "TypeScript (the tools' browser tests)" typescript_check_with
  run_check "Shell scripts (the tools', ShellCheck)" shellcheck_tools_scripts
  report
}

main "$@"
