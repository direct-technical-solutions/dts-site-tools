# Changelog

What changed in each release, for the sites that use the tools. Each release names every new or
changed `site.json` field, and every change to what `bin/check` gives a site's own checks
(`tests/checks/*.sh`). The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow [Semantic Versioning](https://semver.org/), where below 1.0 a minor version may
change how a site calls the tools.

## [0.8.2] - 2026-12-02

### Fixed

- The plugin-updates workflow (`site-plugin-updates.yml`) switches on auto-merge for Dependabot's
  plugin updates only when the site's `main` requires both `check / check` and `check / dev-site`
  (its branch protection, read from GitHub). On a `main` that required no checks, GitHub's
  auto-merge merged at once, before the checks had finished. Now the job fails, naming the checks
  `main` does not require, and the pull request waits for the user. A site whose `main` is
  protected as the starter's `docs/GITHUB_SETTINGS.md` says sees no change.
- The scripts' checker (`tools/js-check`) locks `cross-spawn` 7.1.2 instead of 7.0.6, for advisory
  GHSA-ghv9-86vm-4v8m, which failed `bin/check`'s npm audit. Its `package.json` is unchanged.

### Changed

- The two required checks' names are in `tools/required-checks.sh`, shared by `bin/deploy` and the
  plugin-updates workflow. `bin/deploy` stops when it cannot load that file, instead of going on
  with no required checks.

## [0.8.1] - 2026-11-30

### Added

- `bin/dev-site` refuses to start when `config/contact-form.txt` exists but
  `config/contact-form-mail.json` or `config/contact-form-messages.json` does not, naming the
  missing file (`site_packages_contact_form_files_problem` in `tools/site-packages.sh`). Until now
  a missing mail file gave the form an empty mail setting silently, and a missing messages file
  stopped the build without saying why.

### Changed

- A first deploy to a place (no note there yet) whose page check fails no longer ends with a bare
  "FAILED after the copy": `bin/deploy` says the page check fails until the theme is active and
  names what comes next (activate the theme and the plugins named as new, then run it again). It
  still ends with exit status 1, since the place is not checked until that run passes. A PHP log
  that cannot be read after the copy still gets the usual line.
- The contact form's tests have their own folders, so a site without the form leaves them out:
  `tests/e2e/specs/dev/generic/contact-form.spec.ts` is now
  `tests/e2e/specs/dev/contact-form/contact-form.spec.ts`, and the scenario check
  `tests/scenario/generic/dev-contact-form-settings.sh` is now
  `tests/scenario/contact-form/dev-contact-form-settings.sh`.
- `bin/test`'s "Left out:" lines give each folder its own reason.
- `docs/TOOLS.md` describes the tools for any site: the first site's ports, folders, plugins and
  rules, which its own documents hold, are gone.
- Four browser test titles say "centered" and "color", `dev-stylesheet-versions.sh` says
  "labeled" in its output, and the weekly versions check's test-server issue no longer cites a
  plan; the tools' comments no longer cite the first site's plan and use American spellings. A
  comment in `tools/plugin-workflows/check.yml` changed ("canceled"), so `bin/tools-pin` rewrites
  a DTS plugin's `check.yml` on this update, as on every update.

### Fixed

- A site without a contact form (no `config/contact-form.txt`) passes `bin/test`: the form's
  browser test and scenario check are left out and named, and the form's messages file is neither
  mounted nor named to the browser tests, so Docker no longer creates an empty
  `config/contact-form-messages.json` folder in the site. The theme's form-styles test
  (`component-styles.spec.ts`) requires a page with a form only on a site that has one.

### Removed

- The refusal of the form's files under their names from before 0.8.0, in `bin/dev-site` and
  `bin/test` (`site_packages_old_form_files_problem`): every site on the tools has renamed them.

## [0.8.0] - 2026-11-30

### Added

- `bin/dev-site` and `bin/test` refuse to start while `config/` still holds a form file under its old name
  (`booking-form.txt`, `booking-form-mail.json`, `booking-form-messages.json`), naming the new
  one. Without it, a missed rename would leave the dev site without its form and nothing would
  say why. It will be removed in a later release, once the first site's own rename is merged.

### Changed

- **Breaking, for sites:** the booking form is now the contact form, the name every site's form
  fits. Each site renames, in the same change that raises the tools to this release:
  - `config/booking-form.txt`, `config/booking-form-mail.json` and
    `config/booking-form-messages.json` to `config/contact-form.txt`,
    `config/contact-form-mail.json` and `config/contact-form-messages.json`;
  - the form's title in the shortcode on its test page (`tests/dev-content/`), to
    `[contact-form-7 title="Contact form"]`: the dev site now creates the form as "Contact form".

  With them, `tests/e2e/specs/dev/generic/booking-form.spec.ts` is now `contact-form.spec.ts`,
  the scenario check `dev-booking-form-settings.sh` is now `dev-contact-form-settings.sh`, and
  `site_packages_booking_form_problem` (`tools/site-packages.sh`) is now
  `site_packages_contact_form_problem`, for a site's own checks that call it. Staging's and live's
  forms are typed in by hand and are not affected.
- The tools' comments and `docs/TOOLS.md` give their reasons in plain words instead of citing the
  first site's plan, and `SITE_DIR`'s example is a second site kept in a folder of the
  repository. A comment in `tools/site-workflows/check.yml` changed ("canceled"), so
  `bin/tools-pin` rewrites the site's `check.yml` on this update, as on every update.
- `tools/site-settings.md`'s `slug` entry is corrected: the theme's PHP constants carry the fixed
  prefix `DTSTHEME_`, never the slug.

- `bin/check`'s component check (`tools/theme-components.sh`) finds the stylesheets a theme names
  one by one in `functions.php` and every PHP file under `includes/` (until now only
  `functions.php` and `includes/video-facade.php`), and counts any `DTSTHEME_…_STYLESHEET`
  constant (until now only the form's and the video facade's). A theme can move its code into its
  own `includes/` files, or add a component with its own stylesheet, without a tools release.
  The block components' list, `DTSTHEME_COMPONENT_STYLES`, stays in `functions.php`. Every theme
  that passed before still passes.

## [0.7.0] - 2026-11-27

### Changed

- The shared contact form test (`tests/e2e/specs/dev/generic/booking-form.spec.ts`) fills only
  the two fields every site's form has, the required "Your name" and "Your email", and puts its
  unique word in the name (template plan T32). A site's other fields are its own and stay empty,
  so they must be optional.

### Removed

- **Breaking, for a site's own checks:** `tools/site-layer.sh` (`site_layer_listed_files`,
  `site_layer_differences`) and its test. Its last user was the starter's check in the first
  site, which leaves with the starter's own repository (template plan 2.4c).
  `tools/site-layer-files.txt` stays, as the list of a site's own theme files for copying a
  shared change by hand (T29).

## [0.6.0] - 2026-11-27

### Added

- **Breaking, for a site's theme:** `bin/check` requires the theme's `site-facts.json` and checks
  it against the rules in `tools/site-facts.jq` (template plan 2.4b-2, T31): the site's facts the
  shared theme code reads (old addresses, the organization's types, the towns served, the
  outside sources its pages need), moved out of PHP. Each entry has a `reason`; each old address
  is a lower-case path; each outside source a directive and an `https://` address the Site
  Hardening plugin accepts; `Organization` is among the types; no old address appears twice.
  Each problem is named by its entry. Tried on known examples (`tests/tools/site-facts/`).
- A site's own checks may call `site_facts_problems <file>` (`tools/site-settings.sh`), as the
  starter's check does for its theme.
- A scenario check (`tests/scenario/generic/dev-site-facts.sh`): the theme reads a valid
  `site-facts.json` as written, and a missing or broken file, or one fact of the wrong shape,
  leaves the defaults and a line in the PHP error log.

### Changed

- **Breaking:** the site layer (`tools/site-layer-files.txt`) names `site-facts.json` and
  `includes/site-text.php` (the guide's link example, translated text) in place of
  `includes/site-facts.php`.
- The rule engine of `tools/site-settings.jq` is shared: `rules_problems_at` takes the file's
  name for a problem with the whole file; `site_settings_problems_at` is unchanged.

### Removed

- **Breaking:** the theme assembly (`tools/site-theme.sh`, its test, and `bin/dev-site`'s
  assembling of a site's `theme/` folder): every site, the starter included, keeps its full
  theme (template plan T29, 2.4b-3).

## [0.5.0] - 2026-11-27

### Changed

- **Breaking:** the shared theme code's names are the same in every site (template plan T30), no
  longer this site's `hbmusic`: PHP `dtstheme_…` and `DTSTHEME_…`, the class
  `Dtstheme_Carousel_Scan`, text domain `dts-theme`, patterns `dts-theme/…`, style and script
  handles `dtstheme-…`, the event `dts-theme:player-added`, the picture folder
  `dts-theme-video-pictures`, the script module `@dts-theme/video-shared`. The shared tests
  (`dev-organization-areas`, `dev-patterns`, `dev-stylesheet-versions`, `dev-video-pictures`,
  `component-styles.spec.ts`) and the scripts' type check (`tools/js-check/tsconfig.json`) use
  them, so a site's theme must use them too.
- **Breaking, for a site's own checks:** `bin/check` no longer sets `SITE_PHP_PREFIX` (the theme's
  prefix no longer comes from the slug); it loads `tools/theme-tokens.sh` itself, so a site's own
  check that loads it again fails on its readonly settings and must drop that line.

### Added

- `bin/check` runs the theme's component checks for every site (`tools/theme-components.sh`):
  the named component stylesheets and the files match both ways, every design token used is
  defined, every `site-…` component appears on the example pages or in a template part. Until
  now a site's own `tests/checks/components.sh`, which a site deletes. Tested on known examples
  (`tests/tools/theme-components/`).

## [0.4.2] - 2026-11-27

### Added

- Site Hardening's tests check that WordPress's emoji support is gone, which Site Hardening 0.4.0
  removes: the scenario (`dev-site-hardening`) finds no emoji script or styles on the home page
  and a post's embed, and no emoji pictures from WordPress.org in the feed or an HTML email;
  `hardening.spec.ts` finds no emoji script or styles on the admin's dashboard. A site on Site
  Hardening 0.3.0 fails the admin test even where its theme removes emoji support at `init`,
  since WordPress adds the admin's emoji hooks after `init`.

### Changed

- Comments and `docs/TOOLS.md` no longer say that template plan 2.3 moves the shared theme code
  into a plugin; the starter gets its own copy at 2.4 (T29).

### Fixed

- The Site Hardening scenario deletes its unfiltered-HTML probe drafts: their ids were collected
  in a subshell, so the cleanup never saw them and each run left two drafts on the dev site.

## [0.4.1] - 2026-11-27

### Changed

- Each site has its own downloaded plugins (template plan T28): `bin/dev-site`, `bin/test` and the
  scenario checks read `site-packages/` from the site worked on, so `SITE_DIR=starter` installs
  the starter's `starter/site-packages/`, never the repository's. A site worked on without its
  own list stops at "composer.lock is missing". `bin/check` and `bin/versions-check` read the
  repository's, as before; a site without `SITE_DIR` sees no change.

### Fixed

- The read-only code scenario (`dev-code-mounts`) works for a site without a `plugins/` folder,
  as `bin/check` does since 0.4.0: it checked a folder literally named `plugins/*` and failed.
- The stylesheet versions scenario (`dev-stylesheet-versions`) finds a downloaded plugin's
  stylesheet among the downloaded plugins: it looked only in `plugins/`, so it failed for Song
  List since it became a download.

## [0.4.0] - 2026-11-26

### Added

- DTS's own plugins as downloaded plugins (template plan T25): a site lists one in
  `site-packages/composer.json` as `dts/<slug>` at a release tag of its repository
  `direct-technical-solutions/dts-<slug>`. `bin/check`, `bin/dev-site` and `bin/deploy` accept
  one only as GitHub's archive of the release commit the lock records, from that repository;
  `bin/dev-site` and `bin/deploy` also require the download's header to name the pin's version
  (the tag without its `v`). `bin/deploy`'s pins line, its "never lower" check and its copy
  cover them, and its downloaded plugins' section names GitHub when one is there. Their updates
  wait for the user, as before for anything that is not a WordPress.org plugin.
- `bin/check`, `bin/dev-site` and `bin/deploy` refuse two downloaded plugins sharing one folder,
  and a plugin both in `localPlugins` and downloaded.
- `bin/plugin-check`, for a DTS plugin's own repository (template plan T26): Composer's
  validation and audit, the plugin's file rules (Composer name `dts/<slug>` and type
  `wordpress-plugin`, main file `<slug>.php` with `Update URI: false`, a plain `Version:` that
  `CHANGELOG.md`'s newest release names), PHPCS and PHPStan with the plugin's own settings, the
  check settings left out of the release download (`export-ignore`), actionlint and the caller's
  pin; `--tag v<version>` also checks a tag names the header's version, before it is pushed and
  on each tag run. The shared workflow `plugin-check.yml` runs it; a plugin calls it from the
  `check.yml` that `bin/tools-pin` writes from `tools/plugin-workflows/`.
- `bin/dev-site` refuses a downloaded DTS plugin that names anything in the site's
  `namesSharedCodeMustNotUse`, or whose main file lacks `Update URI: false`: each site checks the
  shared plugins it installs against its own names, as it checks the tools.

### Changed

- `bin/check`'s download check is named "Site packages: every download from its trusted source"
  (it was "downloads come from WordPress.org") and also refuses plugins the tools cannot install.
- `bin/test` leaves out the tests of every plugin the dev site does not install, for every site
  (it did so only for a site other than the tools' own repository's), and names each.
- The `dev-site` job gives `bin/dev-site` the run's read-only token as `COMPOSER_AUTH`, which
  `bin/dev-site` and `bin/deploy` pass to `site-packages/`'s Composer when set: DTS's plugins
  download from GitHub's API, which limits requests without one.
- `bin/versions-check`'s alert for a release never proposed reads only WordPress.org's plugins.
- `bin/tools-pin` writes a plugin's caller in a repository whose `composer.json` is of type
  `wordpress-plugin`, and a site's three callers anywhere else, as before.
- The plugin header helpers moved from `tools/site-packages.sh` to `tools/plugin-header.sh`, and
  the names check's word search to `tools/site-settings.sh` (`site_settings_names_in`, given the
  settings file); a site's own checks that called `shared_code_names_nothing_of_this_site` keep
  working.

### Fixed

- `bin/dev-site` replaces a downloaded plugin's folder before copying it: a dev site built before
  a plugin moved from `localPlugins` to a download kept its empty mount point in the files
  volume, and the copy landed one level too deep, so WordPress did not find the plugin.
- `bin/check` works for a site without a `plugins/` folder (all its plugins downloaded, as a new
  site from the starter): it no longer mounts the folder regardless, which made Docker create it
  owned by root, and the names and "Update URI" checks look only at the plugin folders that
  exist (the names check says when there are none; the "Update URI" check failed on an empty
  folder's bare pattern).
- The dev site's debug log rule counts DTS's downloaded plugins (`dts/*` in
  `site-packages/composer.lock`) as the site's own code, as they were while in `localPlugins`:
  a notice from one fails the tests again instead of being only shown.

## [0.3.1] - 2026-11-26

### Changed

- `bin/deploy`'s messages made simple to read: five sections (what goes out; the downloaded
  plugins; what rsync will change, before "yes"; what rsync changed; after the copy), each a
  header with its time and source and its lines indented. rsync's lists are one list, each line
  naming the file by its path under `wp-content/` (`--out-format='%i %o <folder path>/%n'`
  replaces `--itemize-changes`), under one line naming every folder compared, and
  `no file will change` when nothing does. Git's full list is gone: git is a one-line
  cross-check of rsync's list for the site's own code, or names each file only one side lists.
  The downloaded plugins' section says whether their pins changed since the place's commit, and
  the plugins whose every file matches share one line.
- `bin/deploy`'s tested-commit line no longer says "by squash or rebase": GitHub does not record
  a pull request's merge method, and the proof, the same files as its tested last commit, does
  not need one.

## [0.3.0] - 2026-11-26

### Changed

- `bin/deploy`'s messages come straight from git and rsync. Before "yes": what git says changed
  in the site's own code since the commit the server's note names, and rsync's dry run of
  exactly the copy that follows, folder by folder, with one line when the two disagree about the
  site's own code. After "yes": rsync's own list for each folder and whether it matches the
  preview. The per-folder change counts and the `copies, in order` line are gone.
- `bin/deploy` no longer copies file times (`-t`), so a file with the same content is neither
  listed nor touched. Each file it does copy gets the time of the copy on the server.
- `bin/deploy` makes a second dry run after the copy, and stops without writing the note when it
  still lists anything.
- The tested-commit line says the pull request was merged by squash or rebase, and that the
  merge made a new commit with the same files as its tested last commit.
- `site-plugin-updates.yml` merges Dependabot's plugin updates by squash (it rebased), passing
  Dependabot's own commit message and binding the merge to the head commit it checked; a pull
  request with more than one commit waits for review. **A site switching to this release must
  allow squash merges** in its repository's settings, or its plugin updates stop merging
  themselves.
- The README names the trap in a site that once committed its own `bin/`, and its fix.
- PHPStan 2.3.6 (was 2.3.5), and the CSS linter's `@stylistic/stylelint-plugin` 6.0.1 (was
  6.0.0).

### Fixed

- `bin/tools-update` runs in the tools' own repository again: it looked for a site's
  `site.json` and refused there. It now works on the tools' folder alone, refuses an installed
  copy (no `.git`), and shares the self-check's caches; its safeguards are unchanged. The
  self-check tests it with a stand-in Docker.
- `bin/check`'s message for a missing `composer.lock` no longer sends a site to
  `bin/tools-update`, which a site does not have.

## [0.2.0] - 2026-11-24

### Added

- The shared workflows a site calls, pinned by commit: `site-check.yml` (the `check` and
  `dev-site` jobs), `site-versions.yml` and `site-plugin-updates.yml`. Each installs the tools
  from the site's `composer.lock` first, giving Composer the run's read-only token.
- `bin/tools-pin`: writes the site's `check.yml`, `versions.yml` and `plugin-updates.yml` workflows
  from `tools/site-workflows/`, pinned to the commit of the tools release `composer.lock` installs.
- `bin/check`, in a site that installs the tools: the site's three workflows must be exactly what
  `bin/tools-pin` writes. A site switching to this release runs `bin/tools-pin` and commits its
  three files; the required checks' names on GitHub change with them.

### Changed

- `bin/deploy` requires the checks `check / check` and `check / dev-site`, the names GitHub gives
  the shared workflow's jobs when a site calls it (it required `check` and `dev-site`). A site
  switching to this release sets its branch protection to the new names; a commit tested only
  under the old names is refused until its checks run again.
- The install command for a fresh clone, in the README.
- The self-check: every command in `bin/` is one Composer installs into a site (`composer.json`'s
  `bin`), apart from the tools repository's own `bin/tools-update`.

### Fixed

- `bin/tools-pin` is installed into a site's `bin/` (it was missing from `composer.json`'s `bin`).
- The deploy tests work on their own stand-in site even when run from a site's `bin/test`: they
  cleared GitHub's tokens but not `COMPOSER_RUNTIME_BIN_DIR` or `SITE_DIR`, so `bin/deploy` worked
  on the real site and refused its commit.
- A new `.env` names the dev site's shared Compose file where the tools are installed
  (`vendor/dts/site-tools/compose.dev.yaml` in a site), so hand-typed `docker compose` commands
  find it. An existing `.env` keeps its line: a site switching to this release changes its
  `COMPOSE_FILE` by hand.

## [0.1.0] - 2026-11-24

### Added

- The tools as first used by the site they were built in: `bin/dev-site`, `bin/test`,
  `bin/check`, `bin/deploy`, `bin/site-check`, `bin/accessibility-scan`, `bin/screenshots` and
  `bin/versions-check`, with their helpers in `tools/`, the dev site's recipe, and the shared
  browser and scenario tests.
- `site.json`'s fields as described in `tools/site-settings.md`.
- A site's own checks: `bin/check` loads each `tests/checks/*.sh` of the site in name order; each
  calls `run_check` from `tools/check-lib.sh`, with `TOOLS_DIR`, `PROJECT_DIR` and `SITE_DIR` set.
- The PHP checkers at exact versions: PHP_CodeSniffer 3.13.6, WordPress Coding Standards 3.4.1,
  PHPCSUtils 1.2.3, PHPCSExtra 1.5.1, PHPStan 2.3.5, PHPStan for WordPress 2.0.4 and the
  WordPress stubs 7.1.2.

[Unreleased]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.8.2...HEAD
[0.8.2]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.4.2...v0.5.0
[0.4.2]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.4.1...v0.4.2
[0.4.1]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/direct-technical-solutions/dts-site-tools/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/direct-technical-solutions/dts-site-tools/releases/tag/v0.1.0
