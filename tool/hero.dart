/// Draws `doc/hero.svg`, the animation at the top of the README.
///
/// ```sh
/// dart run tool/hero.dart
/// ```
///
/// [_before] is a small file and [_after] is what the tool makes of it. Tokens
/// found in both slide to their new place, the others fade out or in. To change
/// the example, run the tool on the new code and paste its output in [_after].
library;

import 'dart:io';
import 'dart:math';

const _before = r'''
enum Mood { calm, loud }

class Track {
  final String title;
  final Duration length;

  const Track({required this.title, this.length = Duration.zero});
}

String label(Mood mood) {
  switch (mood) {
    case Mood.calm:
      return 'shh';
    case Mood.loud:
      return 'party';
  }
}

List<Track> queue(Track first, Track? next) {
  final tracks = [first, if (next != null) next];
  return tracks;
}

Track intro(String name) {
  return Track(title: 'Intro by ' + name);
}
''';

const _after = r'''
enum Mood { calm, loud }

class const Track({required final String title, final Duration length = .zero});

String label(Mood mood) => switch (mood) {
  .calm => 'shh',
  .loud => 'party',
};

List<Track> queue(Track first, Track? next) => [first, ?next];

Track intro(String name) => .new(title: 'Intro by $name');
''';

const _charWidth = 8.4;
const _lineHeight = 19.0;
const _left = 32.0;
const _top = 74.0;
const _width = 760;

const _keywords = {
  'case', 'class', 'const', 'enum', 'final', 'if', 'new', 'null', //
  'required', 'return', 'switch', 'this',
};

void main() {
  final before = _tokenize(_before);
  final after = _tokenize(_after);
  final pairs = _commonTokens(before, after);
  final kept = {for (final (from, _) in pairs) from};
  final reused = {for (final (_, to) in pairs) to};

  final body = StringBuffer();
  for (final token in before) {
    if (!kept.contains(token)) body.writeln(_text(token, 'gone'));
  }
  for (final (from, to) in pairs) {
    body.writeln(_text(from, 'kept', dx: to.x - from.x, dy: to.y - from.y));
  }
  for (final token in after) {
    if (!reused.contains(token)) body.writeln(_text(token, 'added'));
  }

  final beforeLines = _before.trimRight().split('\n').length;
  final afterLines = _after.trimRight().split('\n').length;
  final height = (_top + beforeLines * _lineHeight + 14).round();
  final note = _top + (afterLines + beforeLines) / 2 * _lineHeight;

  File('doc/hero.svg').writeAsStringSync('''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $_width $height" width="$_width" height="$height" role="img" aria-label="A $beforeLines-line Dart file shrinks to $afterLines lines">
<style>
text { font-family: "Fira Code", "JetBrains Mono", Consolas, Menlo, monospace; font-size: 14px; fill: #d9e2ec; white-space: pre }
.keyword { fill: #7ab8ff } .type { fill: #6fdcc0 } .string { fill: #ffc56b }
.kept { transform: translate(var(--x), var(--y)); animation: move 13s infinite cubic-bezier(.6, 0, .2, 1) }
.gone { opacity: 0; animation: leave 13s infinite }
.added { animation: arrive 13s infinite }
.was { opacity: 0; animation: was 13s infinite }
.note { font-family: system-ui, "Segoe UI", sans-serif; font-weight: 700; font-size: 30px; fill: #ff8a5c }
.small { font-size: 13px; fill: #8296ab }
.all { animation: loop 13s infinite }
@keyframes move { 0%, 33% { transform: none } 45%, 97% { transform: translate(var(--x), var(--y)) } 97.1%, 100% { transform: none } }
@keyframes leave { 0%, 14% { opacity: 1 } 19%, 28% { opacity: 1; fill: #ff6b4a } 34%, 97% { opacity: 0; fill: #ff6b4a } 97.1%, 100% { opacity: 1 } }
@keyframes arrive { 0%, 42% { opacity: 0 } 48%, 97% { opacity: 1 } 97.1%, 100% { opacity: 0 } }
@keyframes was { 0%, 36% { opacity: 1 } 40%, 97% { opacity: 0 } 97.1%, 100% { opacity: 1 } }
@keyframes loop { 0%, 94% { opacity: 1 } 96.5%, 97.5% { opacity: 0 } 100% { opacity: 1 } }
@media (prefers-reduced-motion: reduce) { .kept, .gone, .added, .was, .all { animation: none } }
</style>
<rect width="$_width" height="$height" rx="14" fill="#101722"/>
<path d="M0 46H$_width" stroke="#223044"/>
<g class="all">
<text x="$_left" y="29" class="small">lib/track.dart</text>
<text x="${_width - _left}" y="29" class="small was" text-anchor="end">$beforeLines lines</text>
<text x="${_width - _left}" y="29" class="small added" text-anchor="end">$afterLines lines</text>
$body<g class="added">
<text x="$_left" y="$note" class="note">This space used to be code.</text>
</g>
</g>
</svg>
''');
}

/// The longest common subsequence of the two token lists, as matched pairs.
List<(_Token, _Token)> _commonTokens(List<_Token> a, List<_Token> b) {
  final lengths = List.generate(
    a.length + 1,
    (_) => List.filled(b.length + 1, 0),
  );
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      lengths[i][j] = a[i].text == b[j].text
          ? lengths[i + 1][j + 1] + 1
          : max(lengths[i + 1][j], lengths[i][j + 1]);
    }
  }
  final pairs = <(_Token, _Token)>[];
  var (i, j) = (0, 0);
  while (i < a.length && j < b.length) {
    if (a[i].text == b[j].text) {
      pairs.add((a[i++], b[j++]));
    } else if (lengths[i + 1][j] >= lengths[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return pairs;
}

String _number(double value) =>
    value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

String _text(_Token token, String name, {double? dx, double? dy}) {
  final move = dx == null || dy == null
      ? ''
      : ' style="--x:${_number(dx)}px;--y:${_number(dy)}px"';
  final length = _number(token.text.length * _charWidth);
  final escaped = token.text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  return '<text x="${_number(token.x)}" y="${_number(token.y)}" '
      'class="$name${token.color}" textLength="$length" '
      'lengthAdjust="spacingAndGlyphs"$move>$escaped</text>';
}

List<_Token> _tokenize(String source) {
  final pattern = RegExp(r'\w+|=>|[^\s\w]');
  return [
    for (final (line, text) in source.trimRight().split('\n').indexed)
      for (final match in pattern.allMatches(text))
        _Token(
          match[0]!,
          line,
          match.start,
          quoted: "'".allMatches(text.substring(0, match.end)).length.isOdd,
        ),
  ];
}

class _Token(
  final String text,
  final int line,
  final int column, {
  required final bool quoted,
}) {
  double get x => _left + column * _charWidth;

  double get y => _top + line * _lineHeight;

  String get color => switch (text) {
    _ when quoted || text == "'" => ' string',
    _ when _keywords.contains(text) => ' keyword',
    _ when RegExp('^[A-Z]').hasMatch(text) => ' type',
    _ => '',
  };
}
