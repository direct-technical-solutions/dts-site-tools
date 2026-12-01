#!/usr/bin/env bash
# Reading and checking site.json, the site's facts, against the rules in
# tools/site-settings.jq and the explanation in tools/site-settings.md. Needs jq. Sourced, never
# run; the sourcing script defines TOOLS_DIR and PROJECT_DIR (tools/paths.sh).

# The site the tools work on: this repository's own, unless SITE_DIR names another site's
# folder (a second site kept in this repository, SITE_DIR=second-site), laid out the same way:
# site.json at its top, its test pages' text in tests/dev-content/, its own build steps in
# tests/dev-setup.sh (optional) and its theme in themes/. A relative SITE_DIR is read from the
# site's repository (PROJECT_DIR), wherever the command is typed. Its downloaded plugins are its
# own too (site-packages/); the plugins (plugins/) and the contact form's files (config/) stay
# the repository's. Never exported by this file: a SITE_DIR the user sets reaches
# the scenario checks and tests a script starts through the user's own environment, and an unset
# one leaves every tool, a stand-in copy under test included, on its own repository.
SITE_DIR="${SITE_DIR:-$PROJECT_DIR}"
[[ "$SITE_DIR" == /* ]] || SITE_DIR="$PROJECT_DIR/$SITE_DIR"
SITE_DIR="${SITE_DIR%/}"
readonly SITE_DIR
readonly SITE_SETTINGS_FILE="$SITE_DIR/site.json"
readonly SITE_THEMES_DIR="$SITE_DIR/themes"
readonly SITE_DEV_CONTENT_DIR="$SITE_DIR/tests/dev-content"
readonly SITE_DEV_SETUP_FILE="$SITE_DIR/tests/dev-setup.sh"
# The site's own browser specs, optional: mounted by bin/test and bin/check's
# type check into the tools' tests/e2e/specs/dev/site/, where they run with the shared specs.
readonly SITE_BROWSER_SPECS_DIR="$SITE_DIR/tests/browser"
readonly SITE_BROWSER_SPECS_MOUNT_POINT="/e2e/specs/dev/site"
readonly SITE_SETTINGS_EXPLANATION="$TOOLS_DIR/tools/site-settings.md"
readonly SITE_SETTINGS_RULES_DIR="$TOOLS_DIR/tools"
# Written from site.json (write_site_compose_file); ignored by git, never edited by hand.
readonly SITE_COMPOSE_FILE="$PROJECT_DIR/compose.site.yaml"
# The contact form's three files: a site without contact-form.txt has no form (a DTS site may have
# none), and one with it needs the other two (site_packages_contact_form_files_problem).
readonly CONTACT_FORM_FILE="$PROJECT_DIR/config/contact-form.txt"
readonly CONTACT_FORM_MAIL_FILE="$PROJECT_DIR/config/contact-form-mail.json"
readonly CONTACT_FORM_MESSAGES_FILE="$PROJECT_DIR/config/contact-form-messages.json"
# The components' example pages: neutral content showing each component,
# which travels with the component tests; bin/dev-site builds one page per file, at the file's
# name, outside the menu, and bin/check looks there for every component. The browser tests find
# the same folder from their own (tests/e2e/specs/dev/helpers/test-pages.ts), as the test
# container cannot read this file.
readonly COMPONENT_EXAMPLES_DIR="$TOOLS_DIR/tests/e2e/specs/dev/components/pages"

# The rules as a jq module, followed by a program using them.
site_settings_jq() {
  local program="$1"
  shift
  jq -L "$SITE_SETTINGS_RULES_DIR" "include \"site-settings\"; $program" "$@"
}

# Prints one line per problem in a settings file, nothing for a valid one. Fails, with jq's own
# message, when the file is not JSON at all: then there is nothing to check field by field.
site_settings_problems() {
  local settings_file="$1"
  site_settings_jq 'site_settings_problems' -r "$settings_file"
}

# A theme's site-facts.json: the site's facts the shared theme code
# reads, at the top of the theme's folder. Its rules are in tools/site-facts.jq.
readonly SITE_FACTS_FILE_NAME="site-facts.json"

# Prints one line per problem in a site-facts.json, nothing for a valid one; fails, with jq's own
# message, when the file is not JSON at all. A site's own checks may call it (the starter's theme).
site_facts_problems() {
  local facts_file="$1"
  jq -L "$SITE_SETTINGS_RULES_DIR" -r 'include "site-facts"; site_facts_problems' "$facts_file"
}

# One text value of site.json by its jq path, such as ".theme"; fails when it is missing or not
# text, so a script never goes on with an empty name.
site_setting() {
  local path="$1"
  jq -er "$path | strings" "$SITE_SETTINGS_FILE"
}

# Refuses, with a message, when jq is missing or site.json is missing or breaks its rules, so a
# script never goes on with a wrong or empty setting.
require_valid_site_settings() {
  local problems shown
  shown="$(site_settings_shown_path)"
  command -v jq >/dev/null || { printf 'jq is not installed; the tools need it to read site.json\n' >&2; return 1; }
  [[ -f "$SITE_SETTINGS_FILE" ]] || { printf '%s is missing; tools/site-settings.md lists its fields\n' "$shown" >&2; return 1; }
  problems="$(site_settings_problems "$SITE_SETTINGS_FILE")" || { printf '%s is not valid JSON\n' "$shown" >&2; return 1; }
  [[ -z "$problems" ]] || { printf '%s does not follow its rules: %s\n' "$shown" "$(paste -sd ';' <<<"$problems")" >&2; return 1; }
}

# The settings file's path as a message shows it: relative to the repository where it is inside it.
site_settings_shown_path() {
  printf '%s\n' "${SITE_SETTINGS_FILE#"$PROJECT_DIR"/}"
}

# Whether the tools work on this repository's own site, not another site's folder (SITE_DIR).
is_this_repository_site() {
  [[ "$SITE_DIR" == "$PROJECT_DIR" ]]
}

# The Docker options mounting the site's own browser specs, one per line; nothing for a site
# without them.
site_browser_specs_mount_options() {
  [[ -d "$SITE_BROWSER_SPECS_DIR" ]] || return 0
  printf '%s\n' -v "$SITE_BROWSER_SPECS_DIR:$SITE_BROWSER_SPECS_MOUNT_POINT:ro"
}

# Refuses, naming the script, when SITE_DIR names another site: for the tools that only ever act
# on this repository's site (deploying it, its screenshots).
refuse_other_site() {
  local script_name="$1"
  is_this_repository_site && return 0
  printf '%s works on this repository'"'"'s own site only; SITE_DIR names %s\n' "$script_name" "${SITE_DIR#"$PROJECT_DIR"/}" >&2
  return 1
}

# The Docker names built from the site's slug: the download caches, and the dev
# site's database volume, which Docker Compose names "<project>_db_data" after compose.dev.yaml's
# project, "<slug>-dev". They are the names this site always had, so no cache or database is lost.
# Sets COMPOSER_CACHE_VOLUME, NPM_CACHE_VOLUME and DEV_DATABASE_VOLUME. Refuses, with a message,
# when site.json cannot be trusted (require_valid_site_settings), rather than going on with another
# name.
load_site_volume_names() {
  local slug
  require_valid_site_settings || return 1
  slug="$(site_setting .slug)"
  declare -gr COMPOSER_CACHE_VOLUME="${slug}_composer_cache"
  declare -gr NPM_CACHE_VOLUME="${slug}_npm_cache"
  declare -gr DEV_DATABASE_VOLUME="${slug}-dev_db_data"
}

# The lines a jq program prints from site.json, for lists such as the plugins' slugs.
site_settings_query() {
  local program="$1"
  jq -r "$program" "$SITE_SETTINGS_FILE"
}

# Prints each line of the files and folders given (after the settings file) that names something
# of the site: a word of the settings file's namesSharedCodeMustNotUse (the site's names and its
# host's), matched as plain text, whatever its case, as grep prints it ("<file>:<line>:<text>");
# nothing when none does. Code shared with other sites (the plugins, the tools) must name nothing
# of any one of them, and each site checks the shared code it uses against its own names.
site_settings_names_in() {
  local settings_file="$1" name patterns=()
  shift
  while IFS= read -r name; do
    patterns+=(-e "$name")
  done < <(jq -r '.namesSharedCodeMustNotUse[]' "$settings_file")
  ((${#patterns[@]} > 0)) || return 0
  grep -rniF --exclude-dir=node_modules --exclude=package-lock.json "${patterns[@]}" "$@" || return 0
}

# Prints a line for each test page in a settings file whose content file is missing from the
# content folder, starting with the page's address. bin/dev-site refuses to build without them.
site_settings_missing_test_pages() {
  local settings_file="$1" content_dir="$2" address
  while IFS= read -r address; do
    [[ -f "$content_dir/$address.html" ]] || printf '%s: the test page has no content file %s.html\n' "$address" "$address"
  done < <(jq -r '.testPages[].address' "$settings_file")
}

# Prints a line for each of a settings file's own plugins with no folder in the plugins folder,
# starting with its name. Docker would otherwise mount an empty folder in its place.
site_settings_missing_local_plugins() {
  local settings_file="$1" plugins_dir="$2" plugin_slug
  while IFS= read -r plugin_slug; do
    [[ -d "$plugins_dir/$plugin_slug" ]] || printf '%s: listed in localPlugins, but no folder %s/%s\n' "$plugin_slug" "${plugins_dir#"$PROJECT_DIR"/}" "$plugin_slug"
  done < <(jq -r '.localPlugins[]' "$settings_file")
}

# The docker run arguments that mount the site's own plugins folder read-only at the given path in
# the container, one per line; none when the site has no plugins/ (a site whose plugins are all
# downloaded, as a new site from the starter is). Docker's -v creates a missing host folder, owned
# by root on Linux, so mounting it unconditionally would leave an empty plugins/ in the site.
site_plugins_mount_arguments() {
  local plugins_dir="$1" container_path="$2"
  [[ -d "$plugins_dir" ]] || return 0
  printf '%s\n' -v "$plugins_dir:$container_path:ro"
}

# The site's own plugin folders, one per line, without the trailing slash; none when plugins/ is
# missing or empty. Files beside the folders are not plugins and are left out.
site_plugin_folders() {
  local plugins_dir="$1" plugin_folder
  [[ -d "$plugins_dir" ]] || return 0
  for plugin_folder in "$plugins_dir"/*/; do
    # Without nullglob an empty folder leaves the pattern itself, which names no folder.
    [[ -d "$plugin_folder" ]] && printf '%s\n' "${plugin_folder%/}"
  done
  return 0
}

# A folder as compose.site.yaml names it: relative to the site's repository, where Compose reads
# the recipe, when the folder is inside it (the file then names no home folder); absolute
# otherwise, as the tools' own folder is once they are installed apart.
compose_mount_source() {
  local folder="$1"
  if [[ "$folder" == "$PROJECT_DIR"/* ]]; then
    printf './%s\n' "${folder#"$PROJECT_DIR"/}"
    return 0
  fi
  printf '%s\n' "$folder"
}

# .env's COMPOSE_FILE: the dev site's two recipe files as Docker Compose finds them for commands
# typed in the site's repository, the tools' shared one where the tools are (the repository's top
# in the tools' own repository, vendor/dts/site-tools/ in a site) and the site's own written one.
# The tools themselves always name both files and never read it.
dev_compose_files() {
  printf '%s:%s\n' "$(compose_mount_source "$TOOLS_DIR/compose.dev.yaml")" \
    "$(compose_mount_source "$SITE_COMPOSE_FILE")"
}

# Writes compose.site.yaml, the dev site's own part of its recipe, from site.json:
# the project's name ("<slug>-dev", which also names the database volume) and the folders
# mounted read-only, the theme, each of the site's own plugins and the tools' dev-only must-use
# plugins, for the site and for WP-CLI. compose.dev.yaml holds the rest, the
# same for every site; Docker Compose merges the two. Written whole by bin/dev-site, bin/check and
# bin/screenshots each time they start, so it follows site.json; replaced in one step, so a
# reader never sees half a file.
write_site_compose_file() {
  local slug theme plugin_slug mounts
  slug="$(site_setting .slug)"
  theme="$(site_setting .theme)"
  mounts="      - $(compose_mount_source "$SITE_THEMES_DIR/$theme"):/var/www/html/wp-content/themes/$theme:ro"$'\n'
  mounts+="      - $(compose_mount_source "$TOOLS_DIR/config/dev-mu-plugins"):/var/www/html/wp-content/mu-plugins:ro"$'\n'
  while IFS= read -r plugin_slug; do
    mounts+="      - ./plugins/$plugin_slug:/var/www/html/wp-content/plugins/$plugin_slug:ro"$'\n'
  done < <(site_settings_query '.localPlugins[]')
  {
    printf '# Written from site.json by tools/site-settings.sh (write_site_compose_file); do not edit:\n'
    printf '# bin/dev-site, bin/check and bin/screenshots write it again. The rest is in compose.dev.yaml.\n'
    printf 'name: %s-dev\n\nservices:\n  wordpress:\n    volumes:\n%s  cli:\n    volumes:\n%s' "$slug" "$mounts" "$mounts"
  } >"$SITE_COMPOSE_FILE.new"
  mv "$SITE_COMPOSE_FILE.new" "$SITE_COMPOSE_FILE"
}

# Prints a line, starting with "theme", when a settings file's theme names no folder in the themes
# folder; nothing otherwise. Every check of the theme reads that folder.
site_settings_theme_problem() {
  local settings_file="$1" themes_dir="$2" theme
  theme="$(jq -r '.theme' "$settings_file")"
  [[ -d "$themes_dir/$theme" ]] && return 0
  printf 'theme: "%s" names no folder in %s\n' "$theme" "${themes_dir#"$PROJECT_DIR"/}"
}

site_settings_field_names() {
  site_settings_jq 'site_settings_field_names' -n -r
}

# The fields an explanation page explains: each heading "### <field>", backticks allowed.
site_settings_explained_names() {
  local explanation_file="$1"
  sed -nE 's/^### `?([^`]+)`?[[:space:]]*$/\1/p' "$explanation_file"
}

# Prints a line for each field the page does not explain and each heading that names no field;
# nothing when the page and the rules agree.
site_settings_explanation_differences() {
  local explanation_file="$1" fields explained
  fields="$(site_settings_field_names | sort -u)"
  explained="$(site_settings_explained_names "$explanation_file" | sort -u)"
  comm -23 <(printf '%s\n' "$fields") <(printf '%s\n' "$explained") | sed '/^$/d; s/^/not explained: /'
  comm -13 <(printf '%s\n' "$fields") <(printf '%s\n' "$explained") | sed '/^$/d; s/^/explained but not a field: /'
}
