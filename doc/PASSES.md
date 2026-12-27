# The 28 passes

28 small passes. Each one does one job, and you can switch any of them on or off. All run by default except three, which are opt-in: **sort-members** and **collection-elements** because their diffs are bigger, and **unmodifiable-of** because the SDK hasn't deprecated the old form yet.

| Pass | In plain words |
|:--|:--|
| `dot-shorthands` | `Color.blue` becomes `.blue`, `Service()` becomes `.new()`, when Dart can already tell the type. |
| `switch-expressions` | A `switch` that just picks a value becomes a switch expression. |
| `expression-bodies` | A function that only returns something gets a `=>`. |
| `string-interpolation` | `'Hi ' + name` becomes `'Hi $name'`. |
| `cascades` | `x.a(); x.b();` becomes `x..a()..b()`. |
| `inline-return` | `final x = f(); return x;` becomes `return f();`. |
| `final-locals` | `var` becomes `final` when the variable never changes. |
| `prefer-inferred-types` | `final String name = 'guest'` becomes `final name = 'guest'`. |
| `null-aware-elements` | `[if (a != null) a]` becomes `[?a]`. |
| `null-aware-spread` | `[if (l != null) ...l]` becomes `[...?l]`. |
| `null-aware-conditionals` | `x == null ? null : x[0]` becomes `x?[0]`. |
| `destructure-for-in` | `entry.key` and `entry.value` in a loop become `:key` and `:value` in the header. |
| `destructure-locals` | Three lines that unpack a value become one. |
| `private-named-parameters` | `Foo({required String name}) : _name = name` becomes `Foo({required this._name})`. |
| `primary-constructors` | A class or enum that only stores its constructor arguments gets a one-line header. |
| `constructor-shorthands` | `Point(this.x)` becomes `new(this.x)`, `factory Point.fromJson` becomes `factory fromJson`. |
| `empty-bodies` | `class AuthLoading extends AuthState {}` becomes `class AuthLoading extends AuthState;`. |
| `super-parameters` | `: super(key: key)` becomes `super.key`. |
| `null-aware-calls` | `if (cb != null) cb!(x);` becomes `cb?.call(x);`. |
| `future-pause` | `await Future.delayed(d)` becomes `await Future.pause(d)`. |
| `wildcard-parameters` | `(_, __) => ...` becomes `(_, _) => ...`. |
| `abstract-final-classes` | A class of only static members becomes `abstract final class`. |
| `organize-imports` | Sorts, groups and removes unused imports. |
| `sort-constructors-first` | Moves constructors to the top of the class. |
| `fix-all` | Runs the same fixes as `dart fix --apply`. |
| `sort-members` (off) | Puts class members in a standard order. |
| `collection-elements` (off) | `list.add(a); list.add(b);` becomes one list literal. |
| `unmodifiable-of` (off) | `List.unmodifiable(xs)` becomes `List.unmodifiableOf(xs)`, when the type stays the same. |

Every name above works with `--only` and `--no-<name>`. See [USAGE.md](USAGE.md).

Everything below comes from the test suite. Under each example there is a short note on when the pass leaves your code alone.

## Less typing

**Dot shorthands.** Drop the type name when the context already says it: arguments, returns, assignments, comparisons, list items, and the start of a chain.

```dart
// before
Service create() => Service();
visibility = Visibility.hidden;
if (mode == Mode.fast) tick();
Duration remaining(DateTime expiry) => expiry.difference(DateTime.now().toUtc());
Color first() => Color.values.first;

// after
Service create() => .new();
visibility = .hidden;
if (mode == .fast) tick();
Duration remaining(DateTime expiry) => expiry.difference(.now().toUtc());
Color first() => .values.first;
```

It also works when the parameter asks for a parent class, as long as that parent has the same member and it leads to the same object. Flutter's geometry classes are made that way:

```dart
// before
Container(
  alignment: Alignment.centerLeft,
  padding: const EdgeInsets.all(8),
  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20)),
)

// after
Container(
  alignment: .centerLeft,
  padding: const .all(8),
  decoration: BoxDecoration(borderRadius: .circular(20)),
)
```

It works inside collections, records, patterns, and factory constructors too:

```dart
// before
final routes = [Route(home), Route(settings)];

final options = [
  (StockReadingType.opening, 'Opening', Icons.sunny),
  (StockReadingType.closing, 'Closing', Icons.night),
];

final label = switch (exception) {
  NetworkException(kind: NetworkFailureKind.timeout) => 'timed out',
  _ => 'unknown',
};

factory AuthTokens.fromJson(Map<String, dynamic> json) {
  return AuthTokens(token: json['token'] as String);
}

// after
final routes = <Route>[.new(home), .new(settings)];

final options = <(StockReadingType, String, IconData)>[
  (.opening, 'Opening', Icons.sunny),
  (.closing, 'Closing', Icons.night),
];

final label = switch (exception) {
  NetworkException(kind: .timeout) => 'timed out',
  _ => 'unknown',
};

factory AuthTokens.fromJson(Map<String, dynamic> json) {
  return .new(token: json['token'] as String);
}
```

> Skipped whenever the type isn't certain: `dynamic`, `Object`, a `var`, or a generic type parameter. If `final Color c = Color.blue` has a type you wrote yourself, it becomes `final Color c = .blue`. If the type was redundant, it is dropped instead (see prefer-inferred-types).

**Switch expressions.** A `switch` that only fills in a value becomes a switch expression. Fall-through cases join with `||`, `default` becomes `_`.

```dart
// before
String token;
switch (charCode) {
  case slash:
  case star:
    token = operatorToken(charCode);
    break;
  case comma:
    token = punctuationToken(charCode);
    break;
  default:
    throw FormatException('Invalid');
}

// after
final token = switch (charCode) {
  slash || star => operatorToken(charCode),
  comma => punctuationToken(charCode),
  _ => throw FormatException('Invalid'),
};
```

> Skipped when a case does more than one thing, assigns to different variables, jumps to a label, or doesn't cover every value.

**Expression bodies and string interpolation.**

```dart
// before
int square(int x) {
  return x * x;
}

String row(String a, String b) => '| ' + a + ' | ' + b + ' |';

// after
int square(int x) => x * x;

String row(String a, String b) => '| $a | $b |';
```

> A body with several statements, or with a comment that would get lost, stays a block. Only real strings are interpolated; `1 + 2` is left alone.

**Cascades.** Stop repeating the variable name.

```dart
// before
final paint = Paint();
paint.color = accent;
paint.strokeWidth = 2.0;
paint.style = PaintingStyle.stroke;

final reporter = Reporter(source);
reporter.error('not found');
reporter.errorHint('check spelling');

// after
final paint = Paint()
  ..color = accent
  ..strokeWidth = 2.0
  ..style = PaintingStyle.stroke;

Reporter(source)
  ..error('not found')
  ..errorHint('check spelling');
```

> Skipped if the variable is reassigned, read in the middle of the run, or passed somewhere.

**Inline return.** Passes chain nicely: cascades, then inline-return, then expression-bodies.

```dart
// before
Connection open(String host, String token) {
  var conn = Connection(host);
  conn.open();
  conn.authenticate(token);
  return conn;
}

// after
Connection open(String host, String token) => Connection(host)
  ..open()
  ..authenticate(token);
```

> Skipped when the variable is used more than once or carries a comment.

## Fewer mistakes

**Final locals.** `var` becomes `final` when nothing ever reassigns it.

```dart
// before
var name = user.displayName;
var multiplier = getMultiplier();

for (var item in items) {
  render(item);
}

// after
final name = user.displayName;
final multiplier = getMultiplier();

for (final item in items) {
  render(item);
}
```

> A variable that is changed anywhere, even inside a closure (`+=`, `++`, `=`), stays `var`. So does a classic `for (var i = 0; i < n; i++)`.

**Prefer inferred types.** If the right-hand side already makes the type obvious, you don't have to repeat it.

```dart
// before
final String name = 'guest';
const int retries = 3;
final List<String> tags = [];
final Logger _log = Logger();

// after
final name = 'guest';
const retries = 3;
final tags = <String>[];
final _log = Logger();
```

> The type is kept when the right-hand side isn't obvious, like `final Foo x = compute()`. This follows the analyzer's own `omit_obvious_*` lints, so `dart fix` won't put the type back.

## Null checks, shorter

```dart
// before
List<int> build(int? a) => [if (a != null) a];
List<int> extend(List<int>? extra) => [0, if (extra != null) ...extra];
int? first(List<int>? xs) => xs == null ? null : xs[0];
String label(Box? box, String fallback) => box != null ? box.name : fallback;

// after
List<int> build(int? a) => [?a];
List<int> extend(List<int>? extra) => [0, ...?extra];
int? first(List<int>? xs) => xs?[0];
String label(Box? box, String fallback) => box?.name ?? fallback;
```

> `?x` reads `x` once, where the old code read it twice. So this only applies to plain locals and parameters, never to a getter or a method call. For the `??` form, the value must be non-nullable, otherwise the two versions would give different answers.

**Null-aware calls.**

```dart
// before
if (onChanged != null) onChanged!(value);
if (widget.onTap != null) {
  widget.onTap!();
}
if (controller != null) controller.dispose();

// after
onChanged?.call(value);
widget.onTap?.call();
controller?.dispose();
```

> Only an `if` with no `else` around a single call on exactly the checked value. That value has to be stable (a local, a parameter, or a final field), and the arguments may not mention it, since it is no longer promoted inside them.

## Small wins

**Future.pause** (Dart 3.13)

```dart
// before
await Future.delayed(const Duration(milliseconds: 300));
await Future.delayed(Duration.zero);

// after
await Future.pause(const Duration(milliseconds: 300));
await Future.pause();
```

> Only when nobody reads the result and there is no callback.

**Wildcard parameters.** Since Dart 3.7, `_` can repeat, so the `__` and `___` written to get around the old rule aren't needed.

```dart
// before
separatorBuilder: (_, __) => const Divider(),
errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),

// after
separatorBuilder: (_, _) => const Divider(),
errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
```

> Named parameters keep their name, which is part of the function's API, and so does a parameter the body reads.

## Unpacking values

**Destructure for-in**

```dart
// before
for (final entry in scores.entries) {
  print('${entry.key} = ${entry.value}');
}

// after
for (final MapEntry(:key, :value) in scores.entries) {
  print('$key = $value');
}
```

**Destructure locals**

```dart
// before
final result = computePair();
final a = result.$1;
final b = result.$2;

final p = getPoint();
final x = p.x;
final y = p.y;

// after
final (a, b) = computePair();

final Point(:x, :y) = getPoint();
```

> Skipped when the variable is used for something else too, or when a comment sits between the lines.

## Tidier classes

**Private named parameters**

```dart
// before
class User {
  final String _name;
  User({required String name}) : _name = name;
}

// after
class User {
  final String _name;
  User({required this._name});
}
```

**Primary constructors** (stable since Dart 3.13)

```dart
// before
class Point {
  final int x;
  final int y;
  Point(this.x, this.y);
}

class Config {
  final String host;
  final int port;
  const Config({required this.host, this.port = 8080});
}

class Range {
  final int min;
  final int max;
  Range(this.min, this.max) : assert(min <= max);
}

class Scaled {
  final int _value;
  Scaled(int raw) : _value = raw * 2;
}

class Vec {
  final int x;
  final int y;
  const Vec._(this.x, this.y);
  factory Vec.zero() => const Vec._(0, 0);
}

enum Planet {
  mercury(3.3),
  venus(4.8);

  const Planet(this.mass);
  final double mass;
}

// after
class Point(final int x, final int y);

class const Config({required final String host, final int port = 8080});

class Range(final int min, final int max) {
  this : assert(min <= max);
}

class Scaled(int raw) {
  final int _value = raw * 2;
}

class const Vec._(final int x, final int y) {
  factory Vec.zero() => const Vec._(0, 0);
}

enum Planet(final double mass) {
  mercury(3.3),
  venus(4.8),
}
```

Default values, optional `[...]` parameters and `required` are kept as they were. An `assert` moves to the constructor's own body (`this : ...`), and a field set in the initializer list gets its value where it's declared.

> Skipped when the class is abstract, is extended in the same file, has a second generative constructor, or a constructor body or `super(...)` call. Also skipped when the constructor has a doc comment, an annotation or any comment, or a field it would move has one, because the header has nowhere to put them. Factory and redirecting constructors stay in the body. A Flutter widget that forwards `super.key` is left alone unless you opt in (see the `super-parameters` setting under [Keep settings in your project](#%EF%B8%8F-keep-settings-in-your-project)), because that rewrites nearly every widget. A non-const `@immutable` class that keeps an initialized field in its body is skipped too, to dodge a Dart 3.13 lint bug that would make `dart fix` add an invalid `const`.

**Constructor shorthands** (Dart 3.13). Inside the class, a constructor no longer repeats the class name. Calls don't change.

```dart
// before
class Point {
  const Point(this.x, this.y);
  const Point.origin() : x = 0, y = 0;
  factory Point.fromJson(Map<String, Object?> json) => Point(json['x'] as int, json['y'] as int);
  final int x;
  final int y;
}

enum Level {
  low(1),
  high(2);

  const Level(this.value);
  final int value;
}

// after
class Point {
  const new(this.x, this.y);
  const new origin() : x = 0, y = 0;
  factory fromJson(Map<String, Object?> json) => Point(json['x'] as int, json['y'] as int);
  final int x;
  final int y;
}

enum Level {
  low(1),
  high(2);

  new(this.value);
  final int value;
}
```

> An enum constructor is always constant, so its `const` goes too. A comment between the class name and the parameters keeps the old form.

**Empty bodies** (Dart 3.13). Very common in sealed hierarchies and exceptions.

```dart
// before
sealed class AuthState {}
final class AuthInitial extends AuthState {}
class NetworkException implements Exception {}
mixin Loggable {}

// after
sealed class AuthState;
final class AuthInitial extends AuthState;
class NetworkException implements Exception;
mixin Loggable;
```

> A body with a comment inside stays as it is. Enums always have a body.

**Super parameters**

```dart
// before
class MyWidget extends Widget {
  const MyWidget({Key? key}) : super(key: key);
}

class Book extends Item {
  const Book(String sku, this.cost) : super(sku);
  final double cost;
}

// after
class MyWidget extends Widget {
  const MyWidget({super.key});
}

class Book extends Item {
  const Book(super.sku, this.cost);
  final double cost;
}
```

> Only when the parameter is handed straight to the parent, unchanged.

**Abstract final classes**

```dart
// before
class AppColors {
  AppColors._();
  static const primary = Color(0xFF0175C2);
  static const secondary = Color(0xFF13B9FD);
}

// after
abstract final class AppColors {
  static const primary = Color(0xFF0175C2);
  static const secondary = Color(0xFF13B9FD);
}
```

> Needs the whole project in view: skipped if the class is created, extended, implemented or mixed in anywhere, or already has a class modifier. The empty private constructor goes away, since `abstract final` already blocks instances, unless your project turns on `avoid_classes_with_only_static_members`, which that constructor keeps quiet. In a package you publish (no `publish_to: none`), the classes it exports to its users are left alone: their code could extend or create them, and the tool can't see it.

## Housekeeping

**Organize imports**

```dart
// before
import 'models.dart';
import 'dart:math';
import 'dart:convert'; // unused

// after
import 'dart:math';

import 'models.dart';
```

**Sort constructors first** (keeps `sort_constructors_first` happy). A class with a `// ignore: sort_constructors_first` comment keeps the order you chose.

```dart
// before
class Account {
  final String id;
  Account(this.id);
  void deposit(int n) {}
}

// after
class Account {
  Account(this.id);
  final String id;
  void deposit(int n) {}
}
```

**Fix all.** Runs `dart fix --apply`, so it picks up whatever lints your own project turns on, including the ones new Dart versions add.

```dart
// before
class Dog extends Animal {
  String speak() => 'woof';
}

// after
class Dog extends Animal {
  @override
  String speak() => 'woof';
}
```

> The Dart 3.13 lint `use_primary_constructors` does the same job as the primary-constructors pass. They never clash: the pass runs first, so `dart fix` finds nothing left to do.

## Opt-in passes

**Collection elements** (`--collection-elements`). Turns a build-it-step-by-step list into a single literal.

```dart
// before
final items = <Widget>[];
items.add(header);
if (showBody) items.add(body);
for (final s in sections) items.add(s);

// after
final items = <Widget>[
  header,
  if (showBody) body,
  for (final s in sections) s,
];
```

> It's off by default because it turns several statements into one expression, which is a bigger change than any other pass makes. It only starts from an empty literal, and stops at the first statement that reads the list while it's being built.

**Sort members** (`--sort-members`). Puts fields first, then constructors, getters and setters, then methods, sorted by name.

```dart
// before
class Account {
  void deposit(int n) {}
  Account(this.id);
  final String id;
}

// after
class Account {
  final String id;
  Account(this.id);
  void deposit(int n) {}
}
```

> It never changes what your code does, but it can move hundreds of lines and make `git blame` point at the move. That's why it's opt-in. Run it on its own commit:
>
> ```sh
> dart_modernize --only sort-members,sort-constructors-first
> ```
>
> Fields keep their relative order, so a field that reads another field during initialization still runs after it.

**Unmodifiable of** (`--unmodifiable-of`). The SDK is preparing to deprecate `List.unmodifiable` and `Map.unmodifiable`, which take an untyped argument.

```dart
// before
final List<int> ids = List.unmodifiable(<int>[1, 2]);
Map<String, int> freeze(Map<String, int> m) => Map.unmodifiable(m);

// after
final List<int> ids = List.unmodifiableOf(<int>[1, 2]);
Map<String, int> freeze(Map<String, int> m) => Map.unmodifiableOf(m);
```

> Only when the result keeps exactly the same type. `List.unmodifiable([1, 2])` with no context is a `List<dynamic>`, while `List.unmodifiableOf` would make it a `List<int>`, so it stays.
