<div align="center">

# dart_modernize

**Same program. Less code to read.**

[![pub package](https://img.shields.io/pub/v/dart_modernize.svg)](https://pub.dev/packages/dart_modernize)
[![sdk](https://img.shields.io/badge/dart-%3E%3D3.13-0175C2.svg)](https://dart.dev)
[![license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

<img src="https://raw.githubusercontent.com/isyll/dart_modernize/main/doc/hero.svg" width="760" alt="A 26-line Dart file shrinks to 12 lines. The removed code piles up at the bottom, under the words: this space used to be code.">

</div>

That's one real run on one small file: seven passes, 26 lines down to 12, not a character typed by hand.

Dart keeps getting nicer to write, and the code you wrote last year gets none of it for free. `dart_modernize` reads your whole project, types included, and rewrites it in today's Dart. When it can't prove a change is safe, it leaves the line alone.

## Point it at your worst file

```sh
dart pub global activate dart_modernize

dart_modernize --dry-run   # look, don't touch: prints the diff
dart_modernize             # do it
```

## What gets lost along the way

| You wrote | You keep |
|:--|:--|
| `Color c = Color.blue;` | `Color c = .blue;` |
| `'Hello, ' + name + '!'` | `'Hello, $name!'` |
| `[a, if (b != null) b]` | `[a, ?b]` |
| `if (onTap != null) onTap!();` | `onTap?.call();` |
| `xs == null ? null : xs[0]` | `xs?[0]` |
| `final x = load(); return x;` | `return load();` |
| `final q = Queue<int>(); q.add(1); q.add(2);` | `final q = Queue<int>()..add(1)..add(2);` |
| `Foo({Key? key}) : super(key: key);` | `new({super.key});` |
| `(_, __) => 0` | `(_, _) => 0` |
| `class Loading extends AuthState {}` | `class Loading extends AuthState;` |
| a 9-line `switch` that picks a value | a switch expression |
| a class that only stores its arguments | a one-line class |

There are 28 of these. [See them all, with examples and the cases each one refuses to touch.](doc/PASSES.md)

## Flutter people, this one's for you

<div align="center">

<img src="https://raw.githubusercontent.com/isyll/dart_modernize/main/doc/flutter.svg" width="760" alt="In a Flutter widget, Alignment.centerLeft becomes .centerLeft, EdgeInsets.symmetric becomes .symmetric, and BorderRadius.circular becomes .circular. Seven type names fall to the bottom under the words: Flutter already knew.">

</div>

The parameter already says which type it takes, so writing it again tells nobody anything.

On a Flutter workspace of 303 files, one run removed 2,411 lines, wrote 1,075, and added zero analyzer errors.

## It has trust issues, so you don't need any

- **It reads types, not text.** This is the Dart analyzer at work, not find and replace.
- **It checks its own homework.** Every step is analyzed in memory before anything is written, then the whole project is analyzed again. A change that causes an error is taken back, and you're told which error.
- **It cleans up after itself.** Files are backed up first. Kill it halfway and `dart_modernize --restore` puts everything back.
- **It stays out of your diff.** Uncommitted changes? It won't start.
- **It knows when to stop.** Generated code is skipped, and a second run changes nothing.

## Boss it around

```sh
dart_modernize --only dot-shorthands,cascades   # just these
dart_modernize --no-primary-constructors        # anything but that
dart_modernize lib/                             # just this folder
dart_modernize --check                          # fail the CI if code is out of date
dart_modernize --upgrade-sdk                    # project still below Dart 3.13
```

Rather decide once? Put it in `analysis_options.yaml`:

```yaml
dart_modernize:
  enabled:
    - sort-members
  disabled:
    - organize-imports
  exclude:
    - lib/legacy/**
```

## Keep the maintainer non-null

<div align="center">

<a href="https://github.com/sponsors/isyll"><img src="https://raw.githubusercontent.com/isyll/dart_modernize/main/doc/coffee.svg" width="760" alt="A function that drinks a coffee if there is one shrinks from 7 lines to 5, above the words: coffee is currently null."></a>

</div>

This tool is free. If it saved you an afternoon of find and replace, you can [fix that null](https://github.com/sponsors/isyll).

## The long version

- [Every pass](doc/PASSES.md), before and after
- [Every option](doc/USAGE.md), exit codes, settings, skipped files, standalone executables
- [Why the passes run in that order](doc/ORDERING.md)

Needs Dart 3.13 or newer. Tested on 3.13 and 3.14.

Found code it should have shortened, or shouldn't have? [Open an issue](https://github.com/isyll/dart_modernize/issues) with the snippet. Pull requests are welcome too, [here's how](CONTRIBUTING.md).

MIT licensed. Built on the official Dart analyzer.
