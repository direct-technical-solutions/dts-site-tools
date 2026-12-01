#!/usr/bin/env bash
# Which of the tools' tests bin/test leaves out for a site, and the browser tests' options for the
# contact form. Sourced, never run. Tested on stand-ins in tests/tools/left-out-tests/.

# The test folders left out for a site, relative to each test group's top (tests/scenario/ and
# tests/e2e/specs/dev/), one "<folder><TAB><reason>" per line, sorted, given the tools' tests/
# folder, the site's installed plugins (one slug per line) and its contact-form.txt: each
# plugins/<slug> folder whose plugin is not installed, and contact-form when the site has no form
# (a DTS site may have none; bin/dev-site then sets none up).
left_out_test_folders() {
  local tests_dir="$1" installed_plugins="$2" contact_form_file="$3"
  {
    left_out_plugin_folders "$tests_dir" "$installed_plugins"
    [[ -f "$contact_form_file" ]] || printf 'contact-form\tthe site has no config/contact-form.txt\n'
  } | sort -u
}

# Each plugins/<slug> test folder, in either test group, whose plugin is not in the installed list,
# with its reason; a folder in both groups is printed twice and made one by the caller's sort.
left_out_plugin_folders() {
  local tests_dir="$1" installed_plugins="$2" plugin_dir plugin_slug
  for plugin_dir in "$tests_dir"/scenario/plugins/*/ "$tests_dir"/e2e/specs/dev/plugins/*/; do
    [[ -d "$plugin_dir" ]] || continue
    plugin_slug="$(basename "$plugin_dir")"
    grep -qxF "$plugin_slug" <<<"$installed_plugins" ||
      printf 'plugins/%s\ta plugin the dev site does not install\n' "$plugin_slug"
  done
}

# The browser tests' options for the contact form, one per line: its messages file mounted
# read-only and CONTACT_FORM_MESSAGES naming it, given the form's and the messages' files. None
# for a site without the form, since Docker would create a missing file's mount point as an empty
# folder in the site's config/.
contact_form_browser_options() {
  local contact_form_file="$1" messages_file="$2"
  [[ -f "$contact_form_file" ]] || return 0
  printf '%s\n' -v "$messages_file:/config/contact-form-messages.json:ro" \
    -e CONTACT_FORM_MESSAGES=/config/contact-form-messages.json
}
