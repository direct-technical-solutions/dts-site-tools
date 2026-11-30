#!/usr/bin/env bash
# Tests which test folders bin/test leaves out for a site and the browser tests' contact form
# options (tools/left-out-tests.sh), run by the tools' self-check every time, on a stand-in
# tests/ folder: plugins/first-plugin in both test groups, plugins/second-plugin in the browser
# group only. A site without config/contact-form.txt must get contact-form left out and no
# messages mount, since Docker would create the missing file's mount point as an empty folder.
# Needs no dev site; bash, sort and mktemp only.
set -Euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly HERE
WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=tools/left-out-tests.sh
source "$HERE/../../../tools/left-out-tests.sh"

readonly TESTS="$WORK/tests"
readonly FORM_FILE="$WORK/config/contact-form.txt"
readonly MESSAGES_FILE="$WORK/config/contact-form-messages.json"
readonly NO_FORM_FILE="$WORK/no-form/contact-form.txt"
readonly NO_FORM_MESSAGES_FILE="$WORK/no-form/contact-form-messages.json"
readonly FORM_LEFT_OUT=$'contact-form\tthe site has no config/contact-form.txt'
readonly FIRST_PLUGIN_LEFT_OUT=$'plugins/first-plugin\ta plugin the dev site does not install'
readonly SECOND_PLUGIN_LEFT_OUT=$'plugins/second-plugin\ta plugin the dev site does not install'
readonly MESSAGES_MOUNT_POINT=/config/contact-form-messages.json

log() { printf '%s [left-out tests] %s\n' "$(date +%H:%M:%S)" "$*" >&2; }

write_stand_ins() {
  mkdir -p "$TESTS/scenario/plugins/first-plugin" "$TESTS/e2e/specs/dev/plugins/first-plugin" \
    "$TESTS/e2e/specs/dev/plugins/second-plugin" "$WORK/config" "$WORK/no-form"
  printf '[text* your-name]\n' >"$FORM_FILE"
  printf '{}\n' >"$MESSAGES_FILE"
}

# Compares a helper's output with the expected lines (empty: no output), naming the example.
expect_output() {
  local what="$1" expected="$2" actual="$3"
  [[ "$actual" == "$expected" ]] || { log "FAIL  $what: expected \"$expected\", got \"$actual\""; return 1; }
  log "ok    $what"
}

main() {
  local failed=0 installed_both
  write_stand_ins
  installed_both="$(printf '%s\n' first-plugin second-plugin)"
  expect_output "a form and both plugins: nothing left out" "" \
    "$(left_out_test_folders "$TESTS" "$installed_both" "$FORM_FILE")" || failed=1
  expect_output "no form and no plugins: the form's folder and each plugin's, once, with reasons" \
    "$(printf '%s\n' "$FORM_LEFT_OUT" "$FIRST_PLUGIN_LEFT_OUT" "$SECOND_PLUGIN_LEFT_OUT")" \
    "$(left_out_test_folders "$TESTS" "" "$NO_FORM_FILE")" || failed=1
  expect_output "a form: its messages mounted and named" \
    "$(printf '%s\n' -v "$MESSAGES_FILE:$MESSAGES_MOUNT_POINT:ro" -e "CONTACT_FORM_MESSAGES=$MESSAGES_MOUNT_POINT")" \
    "$(contact_form_browser_options "$FORM_FILE" "$MESSAGES_FILE")" || failed=1
  expect_output "no form: no messages options" "" \
    "$(contact_form_browser_options "$NO_FORM_FILE" "$NO_FORM_MESSAGES_FILE")" || failed=1
  [[ ! -e "$NO_FORM_MESSAGES_FILE" ]] || { log "FAIL  no form: the helpers created the messages path"; failed=1; }
  return "$failed"
}

main "$@"
