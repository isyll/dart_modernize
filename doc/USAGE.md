# Using dart_modernize

- [Installation](#installation)
- [Requirements](#requirements)
- [Usage](#usage)
- [Keep settings in your project](#keep-settings-in-your-project)
- [Skipping files](#skipping-files)
- [Will it break my code?](#will-it-break-my-code)
- [How it works](#how-it-works)

## Installation

As a global command:

```sh
dart pub global activate dart_modernize
```

Or as a dev dependency:

```sh
dart pub add --dev dart_modernize
```

Or as a standalone executable: every [GitHub release](https://github.com/isyll/dart_modernize/releases) has one for Linux, macOS and Windows. It still needs a Dart SDK on the machine (it finds it through `DART_SDK`, `FLUTTER_ROOT`, or the `dart` on your `PATH`). Compiled ahead of time, it skips the warm-up of `dart pub global activate`, so it is the fastest way to run the tool, and the most robust on very large projects: under `dart pub global activate`, a deeply nested generated expression (an `operator ==` chaining hundreds of `&&`) can overflow the analyzer's stack. The tool skips such a file and says so, but the executable doesn't need to.

On a large project, run one instance at a time: several runs side by side, next to a Flutter build, can exhaust memory.

## Requirements

Dart SDK `3.13.0` or newer. Every release is tested on Dart 3.13 and on the current stable, 3.14.

The floor is 3.13 because that's where primary constructors became stable, and one of the passes writes them. The tool refuses to run on a project whose SDK constraint allows anything older, instead of producing code that can't compile.

Stuck on an older SDK constraint? `--upgrade-sdk` raises it for you. Or pin an older release of `dart_modernize`; it keeps working. New language features arrive with new releases of the tool.

## Usage

```
dart_modernize [options] [path]
```

With no path it works on the current directory. With no options it runs every on-by-default pass.

### Start here

```sh
# See what would change, write nothing
dart_modernize --dry-run

# Apply it
dart_modernize
```

### Pick your passes

```sh
# Only these passes
dart_modernize --only cascades
dart_modernize --only cascades,inline-return

# Everything except these
dart_modernize --no-primary-constructors
dart_modernize --no-primary-constructors --no-organize-imports

# Turn on an opt-in pass
dart_modernize --sort-members
dart_modernize --collection-elements
```

Every pass has one switch: `--no-<name>` turns off a pass that's on by default, `--<name>` turns on one that's off. `--only` picks the starting set and the switches adjust it. The order you type them in doesn't matter: passes always run in the same fixed order (see [`ORDERING.md`](ORDERING.md)). `dart_modernize --help` lists every name.

### Pick your folder

```sh
# One directory instead of the whole project
dart_modernize lib/

# A pass selection and a folder together
dart_modernize --only cascades lib/
```

The positional argument is always a path. So `dart_modernize cascades` modernizes a folder called `cascades/`, while `dart_modernize --only cascades` runs the cascades pass.

### Use it in CI

```sh
# Fail if any file would change, write nothing
dart_modernize --check

# Same, and print the diff
dart_modernize --check --dry-run
```

`--check` and `--dry-run` take every step a real run takes, in memory: the passes, organize imports, sorting, and `dart format` on a scratch copy. `dart fix` only works on files on disk, so for it they list the files it would change instead of showing a diff (and `--check` counts them).

### Exit codes

| Code | Meaning |
|:--|:--|
| `0` | Done. Everything it changed still compiles. |
| `1` | It stopped on an error, or `--check` found something to change. |
| `2` | It kept its changes but had to revert some files that no longer compiled. They are listed. |
| `64` | Bad command line, or a bad `dart_modernize:` section in `analysis_options.yaml`. |

### Older projects

```sh
# Raise the SDK constraint to ^3.13.0 first, then modernize
dart_modernize --upgrade-sdk
```

The tool needs a project on Dart 3.13 or newer. `--upgrade-sdk` raises the `sdk:` constraint in `pubspec.yaml`, runs `pub get`, and removes the `final` and `var` that Dart 3.13 no longer allows on ordinary parameters (`dart fix --code=extraneous_modifier`), before the passes run.

### All options

| Option | What it does |
|:--|:--|
| `-h, --help` | Show usage and exit. |
| `-v, --version` | Print the version and exit. |
| `-n, --dry-run` | Show the changes as a diff, write nothing. |
| `--check` | Write nothing and exit non-zero if any file would change, like `dart format --set-exit-if-changed`. Prints only a summary on its own; add `--dry-run` for the diff too. |
| `--only <name>` | Run only the named passes. Comma-separate them or repeat the flag. |
| `--no-<name>` | Turn off a pass that's on by default, e.g. `--no-primary-constructors`. |
| `--sort-members` | Turn on sort-members. |
| `--collection-elements` | Turn on collection-elements. |
| `--verbose` | Print per-file progress and the passes that changed nothing. |
| `--[no-]color` | Force color on or off. By default it follows the terminal and respects `NO_COLOR`. |
| `--exclude <glob>` | Skip files matching this glob, relative to the project root. Repeatable. |
| `--[no-]verify` | Check every stage in memory and the written result with `dart analyze`, undo the changes behind any new error, and exit with code 2 if it had to. On by default. |
| `--allow-dirty` | Run even with uncommitted changes in Git. |
| `--line-endings <auto\|lf\|crlf>` | Line endings for rewritten files. `auto` (default) keeps what each file had. |
| `--[no-]format` | Run `dart format` over the files the tool changed. On by default. |
| `--line-length <columns>` | Page width for `dart format`. By default the `formatter: page_width:` of `analysis_options.yaml`, else 80. |
| `--upgrade-sdk` | Raise the SDK constraint to `^3.13.0` first (see Older projects). |
| `--restore` | Put back the files saved by a run that was killed before it finished. |
| `--unmodifiable-of` | Turn on unmodifiable-of. |

## Keep settings in your project

Put your choices in `analysis_options.yaml` so nobody has to retype them:

```yaml
dart_modernize:
  enabled:
    - sort-members        # turn on an opt-in pass
  disabled:
    - organize-imports    # turn off a default pass
    - format              # leave formatting alone
  exclude:
    - lib/generated/**    # extra files to skip
  line_length: 120        # page width for dart format
  options:
    dot-shorthands:
      constructors: false # keep InputDecoration(...), still shorten .center
    primary-constructors:
      super-parameters: true # also promote widgets that forward super.key
  lint_fixes:
    - unnecessary_underscores # apply this lint's dart fix even if not enabled
```

- **`enabled`** turns passes on (handy for the opt-in ones).
- **`disabled`** turns passes off. `format` turns off the final `dart format`.
- **`exclude`** adds globs on top of `analyzer: exclude:` and any `--exclude` flags.
- **`line_length`** sets the page width for `dart format`, like `--line-length`.
- **`options`** tunes a pass without turning it off. `dot-shorthands` takes `constructors` (default `true`): with `false`, `Foo(...)` is never written `.new(...)`, while enum values and static members still get shortened. `primary-constructors` takes `super-parameters` (default `false`): with `true`, a class whose constructor forwards `super.` parameters is promoted too, which covers nearly every Flutter widget.
- **`lint_fixes`** lists lints whose `dart fix` corrections the tool applies during fix-all, whether or not your `analysis_options.yaml` enables them. Your options file is put back afterwards.

Command-line flags win over the file. `--only` replaces the file's selection completely. A pass's own switch beats the file for that pass. Since each pass has a switch in one direction only, use `--only` to run something the file turned off. An unknown name, or one listed under both `enabled` and `disabled`, is an error.

## Skipping files

Some files are never touched, and you can add more.

**Always skipped:**

| What | Why |
|:--|:--|
| `*.g.dart`, `*.freezed.dart`, `*.gen.dart` | Generated code |
| `*.gr.dart`, `*.pb.dart`, `*.pbenum.dart` | Router and protobuf output |
| `build/**` | Build output |
| Files that start with `// GENERATED CODE - DO NOT MODIFY`, `// DO NOT EDIT` or `// AUTO-GENERATED` | Generated code with a plain file name. Only the file's leading comments count. |

**Also skipped, automatically:**

- **Flutter localizations.** If you have an `l10n.yaml`, the `gen-l10n` output it points to (default `lib/l10n/app_localizations.dart`) and every per-language file (`app_localizations_fr.dart`, …) are skipped. Without an `l10n.yaml`, a hand-written `app_localizations.dart` is treated like any other file.
- **Your analyzer excludes.** Anything under `analyzer: exclude:` in `analysis_options.yaml`:

  ```yaml
  analyzer:
    exclude:
      - lib/src/proto/**
      - test/golden/**
  ```

**Extra, just for this tool:**

- **`dart_modernize: exclude:`** in `analysis_options.yaml`, for paths you want this tool to skip but the analyzer to keep seeing.
- **`--exclude`** on the command line, for one-off cases:

  ```sh
  dart_modernize --exclude "lib/legacy/**"
  dart_modernize --exclude "lib/legacy/**" --exclude "test/snapshots/**"
  dart_modernize lib/ --exclude "lib/src/vendor/**"
  ```

## Will it break my code?

It's built so it can't, in five ways.

* **It checks types, not text.** Every edit comes from fully resolved types, so a rewrite always points at the same thing as before. If it can't prove that, it does nothing.
* **It keeps your program's behavior.** Expressions run the same number of times as before, and default values, doc comments and annotations are never dropped.
* **It double-checks itself.** After each group of passes it compares the errors of every file in memory, before anything is written, and takes back the change behind any new one, even when the error shows up in another file (a caller of a constructor whose signature moved). Once the files are written, `dart analyze` checks the whole project again and reverts whatever still broke. A run never leaves code that doesn't compile. (`--no-verify` turns both checks off.)
* **It can't leave a half-done job.** Before writing, it saves a copy of every file it may touch in `.dart_tool/dart_modernize/backup`. If anything fails, the files are put back. If the process is killed, `dart_modernize --restore` puts them back.
* **It won't mix with your work.** It refuses to run on a Git tree with uncommitted changes, so its edits land in their own diff. (`--allow-dirty` overrides that. It doesn't apply under `--dry-run` or `--check`, or outside a Git repo.)

When the final check has to revert a file, the run still keeps every other change. It prints the usual summary, then the reverted files with the passes that touched them and the `--no-<name>` switches that would skip those passes, and exits with code 2.

Also good to know:

* Generated code is skipped (`*.g.dart`, `*.freezed.dart`, localization output, anything marked `DO NOT EDIT`).
* A file pinned to an older Dart with `// @dart = 2.x` is left alone, since the new syntax wouldn't compile there.
* Only the files the tool changed are formatted. A project formatted to another width, or not formatted at all, keeps its layout everywhere else (`--no-format` turns formatting off, `--line-length` sets the width).
* Line endings and UTF-8 BOMs are kept, so you only see the lines that really changed (`--line-endings` overrides).
* New warnings and infos are listed at the end, without undoing anything, so you know before CI does if you run `dart analyze --fatal-infos`.
* Running it twice is safe: the second run changes nothing.

The habit that works best: clean tree, `--dry-run`, read the diff, run it, commit.

## How it works

```
  validate  ──▶  resolve  ──▶  transform  ──▶  finalize
   pubspec       full type      type-safe        fix · organize
   + SDK         resolution     edits, in        sort · format
   check                        ordered passes
```

1. **Validate.** Checks that there's a `pubspec.yaml` with an SDK constraint that requires Dart `3.13.0` or newer.
2. **Resolve.** Loads your project with full type information.
3. **Transform.** Runs the passes in groups, in a fixed order. Each group finishes before the next starts, so a pass can build on what an earlier one wrote, and is checked for new errors before the next one starts. The [ordering notes](ORDERING.md) explain why each pass sits where it does.
4. **Finalize.** Runs `dart fix` (its change to a file is left out if the file would no longer compile), organizes imports, sorts members, moves constructors first, then `dart format` over the files it changed.
5. **Verify.** Runs `dart analyze` over the whole project and reverts the changes behind any new error.

`--verbose` prints how long each group took.
