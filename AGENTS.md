# AGENTS.md

## What this is

`dart_modernize` is a Dart CLI tool that modernizes Dart and Flutter codebases.
It is **not a library**; the public surface is `bin/dart_modernize.dart`.

## Structure

```
bin/dart_modernize.dart              entry point: delegates to lib/
lib/
  dart_modernize.dart                barrel: re-exports lib/src/
  src/
    runner.dart                      CLI argument parsing and dispatch
    modernize_exception.dart         exception type
    cli/
      options.dart                   ArgParser + CliOptions
      config.dart                    dart_modernize: analysis_options section
    analysis/
      project_analyzer.dart          full type resolution, staged overlays, cached errors
      validator.dart                 pubspec / SDK validation
      dart_sdk.dart                  locates the Dart SDK (also from a compiled exe)
      sdk_analysis.dart              runs and parses `dart analyze --format=machine`
      sdk_upgrade.dart               --upgrade-sdk: raises the pubspec SDK constraint
      lint_rules.dart                lints enabled in analysis_options.yaml
    engine/
      source_edit.dart               SourceEdit record (offset, length, replacement)
      edit_collector.dart            collects + applies edits, detects conflicts
      edit_diff.dart                 reduces a rewritten file to one SourceEdit
      import_graph.dart              which project files each file depends on
      file_filter.dart               generated-file exclusion (*.g.dart etc.)
      node_range.dart                declaration range incl. attached comments
      text_shape.dart                line endings and BOM, captured and restored
      import_organizer.dart          sort / group / prune directives
      member_sorter.dart             reorder unit and class members
      constructor_sorter.dart        lift constructors ahead of other members
      unified_diff.dart              dry-run diff formatter
    output/
      reporter.dart                  terminal output and color
    vcs/
      git_worktree.dart              dirty working tree check
    pipeline/
      pipeline.dart                  ModernizePipeline orchestrator: preview, write, finalize, verify
      stage_runner.dart              runs the stages in memory, checks each one for new errors
      run_backup.dart                copies of the files a run may rewrite, for --restore
      type_reference.dart            how a type can be named from a given file
      transformation.dart            Transformation interface
      transformations.dart           buildTransformationStages(), finalize list
      safe_reference.dart            shared helper for the null-aware passes
      transformations/               one file per pass
doc/
  PASSES.md                          every pass, before and after
  USAGE.md                           options, settings, skipped files, safety
  ORDERING.md                        pass stages and finalize order
  hero.svg, flutter.svg              README animations, drawn by tool/hero.dart
tool/
  hero.dart                          draws the README animations in doc/
  campaign.dart                      runs the tool over a real project, fails on breakage
test/
  cli/                               unit tests: options, flags, dry-run, idempotence
  e2e/                               end-to-end combined and robustness tests
  engine/                            unit tests for the edit engine
  golden/                            one golden suite per transformation pass
  fixtures/                          fixture files consumed by golden suites
  output/                            reporter tests
  semantic/                          re-analyzes the tool's output for errors
  vcs/                               git working tree tests
  support/                           shared harness (cli_harness, golden, triggers)
```

## Conventions

- Dart 3.13+. Null-safe. No legacy patterns.
- All logic lives in `lib/src/`. `bin/` only delegates.
- `package:args` for argument parsing, `package:path` for path operations.
- Strict analyzer: `strict-casts`, `strict-inference`, `strict-raw-types` are all on.
- `dart format`, `dart analyze --fatal-infos`, `dart test` must pass before every commit.
- NEVER add decorative comments.
- NEVER use em dashes (—).

## Commit rules: MANDATORY, no exceptions

- **Simple, plain message only.** No conventional commit prefixes (`fix:`, `feat:`, `ci:`, `chore:`, etc.).
- **No `Co-Authored-By`, no `Signed-off-by`, no trailer lines of any kind.** Never append AI attribution or tool metadata.
- **No body, no footer.** One short subject line, done.

Good: `quote help wanted label color`
Bad: `fix: quote help wanted label color to prevent YAML integer parsing` + `Co-Authored-By: ...`

## Working here

```sh
dart pub get                                  # install deps
dart run bin/dart_modernize.dart --help       # run locally
dart test                                     # run tests
dart format $(git ls-files '*.dart' ':!test/fixtures')   # format, sparing the golden fixtures
dart analyze --fatal-infos                    # lint
dart run tool/campaign.dart --name app --local ../app --tests   # run over a copy of a real project
```

The `Real-project campaign` workflow runs `tool/campaign.dart` over pinned
public projects. It is manual only (`workflow_dispatch`): run it before a
release or after a risky change to a pass.

## Releasing

Pushing a `vX.Y.Z` tag triggers `.github/workflows/release.yml`. It reuses
`ci.yml` through `workflow_call` to run the full test suite on the tagged
commit, and publishes to pub.dev only if that job passes, then attaches
standalone executables for Linux, macOS and Windows to the GitHub Release.
Before tagging, bump the version in **all three** places and keep them
identical (`test/cli/version_sync_test.dart` fails when they drift):

1. `pubspec.yaml` `version:`
2. `lib/src/runner.dart` `_version` (what `--version` prints)
3. `CHANGELOG.md` (add a `## X.Y.Z` section; the release notes are pulled from it)

Then commit, push to main, and push the tag `vX.Y.Z`. The push to main runs
nothing on its own; the tag push is what runs the tests (on the tagged commit,
via `release.yml`) and then publishes.

There is also an automated path. `.github/workflows/milestone-release.yml` runs
when the last open issue of a milestone is closed. It writes a `## X.Y.Z`
section (the milestone title is the version) listing every issue in that
milestone, bumps the version in all three places, commits to main, and pushes
the `vX.Y.Z` tag, which hands off to `release.yml` for the pub.dev publish. It
never publishes itself, so the manual tag path above still works unchanged.

It refuses to release out of order or a version that is already done. The
version must be strictly newer than the current one (the newest of the latest
`vX.Y.Z` tag, the top `CHANGELOG` heading, and the pubspec version) and must be
the lowest milestone still ahead of that baseline, so `0.9.0` ships before
`0.10.0`. A later milestone stays blocked until the earlier one ships; once it
does, release the next one with the workflow's manual `workflow_dispatch` (its
issues are already closed, so no new close event fires on its own).

This automation needs a `RELEASE_PAT` repository secret that can push to main
and create tags. The default `GITHUB_TOKEN` cannot be used, because a tag pushed
with it does not start `release.yml`, so the release would stall.
