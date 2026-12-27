/// Draws the animations of the README: `doc/hero.svg`, `doc/flutter.svg` and
/// `doc/coffee.svg`.
///
/// ```sh
/// dart run tool/hero.dart
/// ```
///
/// Each scene is a small file and what the tool makes of it. A beam reads the
/// file from top to bottom. Behind it, tokens found in both versions slide to
/// their new place, the removed ones fall and pile up at the bottom, and the
/// new ones appear. To change an example, run the tool on the new code and
/// paste its output.
library;

import 'dart:io';
import 'dart:math';

const _hero = _Scene(
  file: 'track.dart',
  note: 'This space used to be code.',
  before: r'''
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
''',
  after: r'''
enum Mood { calm, loud }

class const Track({required final String title, final Duration length = .zero});

String label(Mood mood) => switch (mood) {
  .calm => 'shh',
  .loud => 'party',
};

List<Track> queue(Track first, Track? next) => [first, ?next];

Track intro(String name) => .new(title: 'Intro by $name');
''',
);

const _flutter = _Scene(
  file: 'card.dart',
  note: 'Flutter already knew.',
  noteSize: 34,
  room: 120,
  sweep: 1.9,
  loop: 5.8,
  before: r'''
Widget card(String title, {bool wide = false}) => Container(
  alignment: Alignment.centerLeft,
  padding: const EdgeInsets.symmetric(horizontal: 8),
  margin: EdgeInsets.only(left: wide ? 4 : 8),
  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20)),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Text(title, overflow: TextOverflow.ellipsis)],
  ),
);
''',
  after: r'''
Widget card(String title, {bool wide = false}) => Container(
  alignment: .centerLeft,
  padding: const .symmetric(horizontal: 8),
  margin: .only(left: wide ? 4 : 8),
  decoration: BoxDecoration(borderRadius: .circular(20)),
  child: Column(
    mainAxisSize: .min,
    crossAxisAlignment: .start,
    children: [Text(title, overflow: .ellipsis)],
  ),
);
''',
);

const _coffee = _Scene(
  file: 'maintainer.dart',
  note: 'coffee is currently null.',
  noteSize: 32,
  room: 100,
  sweep: 1.5,
  loop: 5.2,
  before: r'''
String release(Coffee? coffee) {
  if (coffee != null) {
    coffee.drink();
  }
  final mood = coffee == null ? 'asleep' : 'awake';
  return 'Maintainer is ' + mood;
}
''',
  after: r'''
String release(Coffee? coffee) {
  coffee?.drink();
  final mood = coffee == null ? 'asleep' : 'awake';
  return 'Maintainer is $mood';
}
''',
);

const _charWidth = 8.4;
const _lineHeight = 19.0;
const _gutter = 38.0;
const _left = 58.0;
const _header = 46.0;
const _top = 74.0;
const _width = 760.0;

const _keywords = {
  'case', 'class', 'const', 'enum', 'final', 'if', 'new', 'null', //
  'required', 'return', 'switch', 'this',
};

void main() {
  File('doc/hero.svg').writeAsStringSync(_hero.draw());
  File('doc/flutter.svg').writeAsStringSync(_flutter.draw());
  File('doc/coffee.svg').writeAsStringSync(_coffee.draw());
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

double _lineY(int line) => _top + line * _lineHeight;

String _number(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String _px(double value) => '${_number(value)}px';

List<String> _split(String source) => source.trimRight().split('\n');

String _text(_Token token, String kind, String animation, String style) {
  final escaped = token.text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  return '<text x="${_number(token.x)}" y="${_number(token.y)}" '
      'class="$kind${token.color}" textLength="${_number(token.width)}" '
      'lengthAdjust="spacingAndGlyphs" '
      'style="animation-name:$animation;$style">$escaped</text>';
}

List<_Token> _tokenize(String source) {
  final pattern = RegExp(r'\w+|=>|[^\s\w]');
  return [
    for (final (line, text) in _split(source).indexed)
      for (final match in pattern.allMatches(text))
        _Token(
          match[0]!,
          line,
          match.start,
          quoted: "'".allMatches(text.substring(0, match.end)).length.isOdd,
        ),
  ];
}

/// Where the fallen tokens come to rest, each on top of what fell before it.
class _Pile(double floor) {
  final _random = Random(4);
  final List<double> _surface = List.filled(_width.round(), floor);

  double get top => _surface.reduce(min);

  /// The center and the angle at which [token] lands.
  (double, double, double) drop(_Token token) {
    final angle = (_random.nextDouble() * 2 - 1) * (token.width < 30 ? 70 : 24);
    final radians = angle.abs() * pi / 180;
    final width = token.width * cos(radians) + 10 * sin(radians);
    final height = token.width * sin(radians) + 10 * cos(radians);

    var best = (0.0, 0.0);
    for (var attempt = 0; attempt < 6; attempt++) {
      final drift = _random.nextDouble() * 420 - 130;
      final x = (token.centerX + drift).clamp(
        width / 2 + 12,
        _width - width / 2 - 12,
      );
      final start = (x - width / 2).floor();
      final floor = _surface.sublist(start, start + width.ceil()).reduce(min);
      if (floor > best.$2) best = (x, floor);
    }
    final (x, floor) = best;
    final start = (x - width / 2).floor();
    _surface.fillRange(start, start + width.ceil(), floor - height * 0.8);
    return (x, floor - height / 2, angle);
  }
}

/// One animation. Times are in seconds.
class const _Scene({
  required final String file,
  required final String before,
  required final String after,
  required final String note,
  final int noteSize = 42,
  final double room = 14,
  final double sweep = 2.6,
  final double loop = 6.8,
}) {
  double get height => _lineY(_split(before).length) + room;

  /// When the scene starts going back to its first frame. The result stays up
  /// for about two and a half seconds: long enough to read, short enough that
  /// nobody takes it for a still image.
  double get rewind => loop - 0.9;

  String draw() {
    final tokens = _tokenize(before);
    final result = _tokenize(after);
    final pairs = _commonTokens(tokens, result);
    final kept = {for (final (from, _) in pairs) from};
    final reused = {for (final (_, to) in pairs) to};
    final beforeLines = _split(before).length;
    final afterLines = _split(after).length;

    final css = StringBuffer();
    final code = StringBuffer();

    for (final line in {for (final (from, _) in pairs) from.line}) {
      css.writeln(_slide('k$line', _readAt(_lineY(line)) + 0.3));
    }
    for (final (from, to) in pairs) {
      final move = '--x:${_px(to.x - from.x)};--y:${_px(to.y - from.y)}';
      code.writeln(_text(from, 'kept', 'k${from.line}', move));
    }

    final arrival = List.filled(afterLines, 0.0);
    for (final (from, to) in pairs) {
      arrival[to.line] = max(arrival[to.line], _readAt(from.y) + 0.6);
    }
    final fresh = result.where((token) => !reused.contains(token)).toList();
    for (final line in {for (final token in fresh) token.line}) {
      css.writeln(_appear('a$line', arrival[line]));
    }
    for (final token in fresh) {
      final delay = 'animation-delay:${_number(token.x / _width * 0.35)}s';
      code.writeln(_text(token, 'added', 'a${token.line}', delay));
    }
    for (var line = 0; line < afterLines; line++) {
      final number = _Token.number(line + 1);
      code.writeln(_text(number, 'fixed', 'none', ''));
    }

    final removals = _removals(pairs, beforeLines - afterLines);
    final falling = [
      for (final token in tokens)
        if (!kept.contains(token)) (token, _readAt(token.y)),
      for (final (index, time) in removals.indexed)
        (_Token.number(beforeLines - index), time),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final pile = _Pile(height - 6);
    final heap = [StringBuffer(), StringBuffer()];
    final names = <(int, double), String>{};
    var settled = 0.0;
    for (final (index, (token, time)) in falling.indexed) {
      final landing = time + 0.12 + _fallTime(token.y);
      settled = max(settled, landing);
      final name = names.putIfAbsent((token.line, time), () {
        final name = 'g${names.length}';
        css.writeln(_fall(name, time, landing));
        return name;
      });
      final (x, y, angle) = pile.drop(token);
      final rest =
          '--x:${_px(x - token.centerX)};--y:${_px(y - token.centerY)};'
          '--r:${angle.round()}deg';
      heap[index % 2].writeln(_text(token, 'gone', name, rest));
    }

    final counter = StringBuffer();
    final sizes = _sizes(removals);
    for (final (index, (time, label)) in sizes.indexed) {
      final last = index == sizes.length - 1;
      css.writeln(_count('c$index', time, last ? null : sizes[index + 1].$1));
      counter.writeln(
        '<text x="${_number(_width - 24)}" y="29" text-anchor="end" '
        'class="count${last ? ' last' : ''}" '
        'style="animation-name:c$index">$label</text>',
      );
    }

    final scale = removals.isEmpty
        ? after.trimRight().length / before.trimRight().length
        : afterLines / beforeLines;
    css
      ..writeln(_impact(settled + 0.3, scale.toStringAsFixed(3)))
      ..writeln(_blink(settled + 0.3));
    final caretX = _left + _split(after).last.length * _charWidth + 3;
    final caretY = _lineY(afterLines - 1) - 12;
    final noteY = (_lineY(afterLines - 1) + pile.top + noteSize * 0.7) / 2;
    final (w, h) = (_number(_width), _number(height));

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h" width="$w" height="$h" role="img" aria-label="$file goes from ${sizes.first.$2} to ${sizes.last.$2}">
<style>
text { --c: #d9e2ec; font-family: "Fira Code", "JetBrains Mono", Consolas, Menlo, monospace; font-size: 14px; fill: var(--c); white-space: pre }
.keyword { --c: #7ab8ff } .type { --c: #6fdcc0 } .string { --c: #ffc56b } .number { --c: #46586c }
.kept, .gone, .added, .count, .note, .caret, .beam, .bar, .even, .odd, .all { animation: ${_number(loop)}s infinite both }
.kept { transform: translate(var(--x), var(--y)) }
.gone, .note { transform-box: fill-box; transform-origin: center }
.gone { transform: translate(var(--x), var(--y)) rotate(var(--r)); fill: #52657a }
.name { --c: #8296ab; font-size: 13px }
.count { --c: #8296ab; font-size: 13px; opacity: 0; animation-timing-function: step-end }
.last { --c: #6fdcc0; font-weight: 700; opacity: 1 }
.note { --c: #ff8a5c; font-family: system-ui, "Segoe UI", sans-serif; font-weight: 800; font-size: ${noteSize}px; letter-spacing: -.5px; animation-name: note }
.caret { fill: #ff8a5c; animation-name: caret }
.beam { opacity: 0; animation-name: beam }
.bar { transform: scaleX(${scale.toStringAsFixed(3)}); fill: #6fdcc0; animation-name: bar }
.even { animation-name: even } .odd { animation-name: odd } .all { animation-name: shake }
$css@media (prefers-reduced-motion: reduce) { * { animation: none !important } }
</style>
<defs>
<clipPath id="card"><rect width="$w" height="$h" rx="14"/></clipPath>
<linearGradient id="trail" x2="0" y2="1"><stop stop-color="#ff8a5c" stop-opacity="0"/><stop offset="1" stop-color="#ff8a5c" stop-opacity=".28"/></linearGradient>
</defs>
<g clip-path="url(#card)">
<rect width="$w" height="$h" fill="#101722"/>
<path d="M0 ${_number(_header)}H$w" stroke="#223044" stroke-width="2"/>
<rect class="bar" y="${_number(_header - 1)}" width="$w" height="2"/>
<text x="24" y="29" class="name">lib/$file</text>
$counter<g class="all">
$code<g class="even">
${heap[0]}</g>
<g class="odd">
${heap[1]}</g>
<rect class="caret" x="${_number(caretX)}" y="${_number(caretY)}" width="8" height="16"/>
<text x="${_number(_width / 2)}" y="${_number(noteY)}" class="note" text-anchor="middle">$note</text>
</g>
<g class="beam"><rect y="-90" width="$w" height="90" fill="url(#trail)"/><rect y="-1" width="$w" height="2" fill="#ffb08f"/></g>
</g>
</svg>
''';
  }

  String _appear(String name, double time) => _keyframes(name, {
    0: 'opacity: 0; fill: #fff; transform: translateY(9px)',
    time: 'opacity: 0; fill: #fff; transform: translateY(9px)',
    time + 0.22: 'opacity: 1; fill: #fff; transform: none',
    time + 0.9: 'opacity: 1; fill: var(--c)',
    rewind: 'opacity: 1; fill: var(--c)',
    rewind + 0.25: 'opacity: 0; fill: var(--c)',
    loop: 'opacity: 0; fill: var(--c)',
  });

  /// A caret after the last line, so the result never looks frozen.
  String _blink(double time) => _keyframes('caret', {
    0: 'opacity: 0',
    for (var i = 0; time + i * 0.4 < rewind; i++)
      time + i * 0.4: 'opacity: ${i.isEven ? 1 : 0}',
    rewind: 'opacity: 0',
    loop: 'opacity: 0',
  }, timing: 'step-end');

  String _count(String name, double from, double? to) => _keyframes(name, {
    0: 'opacity: ${from == 0 ? 1 : 0}',
    if (from > 0) from: 'opacity: 1',
    ?to: 'opacity: 0',
    loop - 0.4: 'opacity: ${from == 0 ? 1 : 0}',
    loop: 'opacity: ${from == 0 ? 1 : 0}',
  });

  String _fall(String name, double time, double landing) {
    String at(String y) =>
        'transform: translate(var(--x), $y) rotate(var(--r))';
    const easeIn = 'animation-timing-function: ease-in';
    const easeOut = 'animation-timing-function: ease-out';
    return _keyframes(name, {
      0: 'transform: none; fill: var(--c)',
      time: 'transform: none; fill: var(--c); $easeOut',
      time + 0.12:
          'transform: translate(0, -5px) rotate(0deg); fill: #ff7a4d; '
          'animation-timing-function: cubic-bezier(.5, 0, .9, .6)',
      landing: '${at('var(--y)')}; fill: #ff7a4d; $easeOut',
      landing + 0.09: '${at('calc(var(--y) - 9px)')}; $easeIn',
      landing + 0.18: at('var(--y)'),
      landing + 1: 'fill: #52657a',
      rewind: '${at('var(--y)')}; fill: #52657a; opacity: 1; $easeIn',
      rewind + 0.4:
          '${at('calc(var(--y) + 130px)')}; fill: #52657a; opacity: 1; '
          'animation-timing-function: step-end',
      rewind + 0.45: 'transform: none; fill: var(--c); opacity: 0',
      loop: 'transform: none; fill: var(--c); opacity: 1',
    });
  }

  double _fallTime(double y) => 0.75 * sqrt(max(height - y, 30) / 480);

  /// The note slams down at [time], and everything around it feels it.
  String _impact(double time, String scale) {
    const easeIn = 'animation-timing-function: ease-in';
    const easeOut = 'animation-timing-function: ease-out';
    final hit = time + 0.16;
    String jump(String name, int by) => _keyframes(name, {
      0: 'transform: none',
      hit: 'transform: none; $easeOut',
      hit + 0.16: 'transform: translateY(-${by}px); $easeIn',
      hit + 0.34: 'transform: none',
      loop: 'transform: none',
    });
    return [
      _keyframes('note', {
        0: 'opacity: 0; transform: scale(2.4)',
        time: 'opacity: 0; transform: scale(2.4); $easeIn',
        hit: 'opacity: 1; transform: none',
        rewind: 'opacity: 1; transform: none; $easeIn',
        rewind + 0.4: 'opacity: 1; transform: translateY(300px)',
        rewind + 0.41: 'opacity: 0; transform: scale(2.4)',
        loop: 'opacity: 0; transform: scale(2.4)',
      }),
      _keyframes('shake', {
        0: 'transform: none',
        hit: 'transform: none',
        hit + 0.05: 'transform: translateY(6px)',
        hit + 0.13: 'transform: translateY(-3px)',
        hit + 0.22: 'transform: none',
        loop: 'transform: none',
      }),
      _keyframes('beam', {
        0: 'opacity: 1; transform: translateY(${_px(_header)})',
        sweep: 'opacity: 1; transform: translateY(${_px(height)})',
        sweep + 0.2: 'opacity: 0; transform: translateY(${_px(height + 90)})',
        loop: 'opacity: 0; transform: translateY(${_px(height + 90)})',
      }, timing: 'linear'),
      _keyframes('bar', {
        0: 'transform: none; fill: #ff8a5c',
        sweep + 0.2: 'transform: scaleX($scale); fill: #ff8a5c',
        sweep + 0.8: 'transform: scaleX($scale); fill: #6fdcc0',
        rewind: 'transform: scaleX($scale); fill: #6fdcc0',
        loop: 'transform: none; fill: #ff8a5c',
      }),
      jump('even', 16),
      jump('odd', 9),
    ].join('\n');
  }

  String _keyframes(String name, Map<double, String> steps, {String? timing}) {
    final easing = timing == null ? '' : '; animation-timing-function: $timing';
    final body = [
      for (final MapEntry(key: time, value: style) in steps.entries)
        '${_number(time / loop * 100)}% { $style$easing }',
    ].join(' ');
    return '@keyframes $name { $body }';
  }

  /// When the beam reaches [y].
  double _readAt(double y) => (y - _header) / (height - _header) * sweep;

  /// When each of the [count] lines disappears. The line a token sits on, minus
  /// the line it ends up on, is how many are gone once the beam has passed it.
  List<double> _removals(List<(_Token, _Token)> pairs, int count) {
    final times = <double>[];
    for (final (from, to) in pairs) {
      while (times.length < from.line - to.line) {
        times.add(_readAt(from.y));
      }
    }
    final last = _readAt(_lineY(_split(before).length - 1));
    return [...times, for (var i = times.length; i < count; i++) last];
  }

  /// The labels of the counter, each with the time it shows up.
  List<(double, String)> _sizes(List<double> removals) {
    if (removals.isNotEmpty) {
      final lines = _split(before).length;
      return [
        (0, '$lines lines'),
        for (final (index, time) in removals.indexed)
          (time, '${lines - index - 1} lines'),
      ];
    }
    var size = before.trimRight().length;
    final result = [(0.0, '$size characters')];
    final after = _split(this.after);
    for (final (line, text) in _split(before).indexed) {
      if (text.length == after[line].length) continue;
      size -= text.length - after[line].length;
      result.add((_readAt(_lineY(line)), '$size characters'));
    }
    return result;
  }

  String _slide(String name, double time) => _keyframes(name, {
    0: 'transform: none',
    time:
        'transform: none; '
        'animation-timing-function: cubic-bezier(.3, 1.25, .5, 1)',
    time + 0.55: 'transform: translate(var(--x), var(--y))',
    rewind + 0.2:
        'transform: translate(var(--x), var(--y)); '
        'animation-timing-function: cubic-bezier(.6, 0, .2, 1)',
    loop: 'transform: none',
  });
}

class _Token(
  final String text,
  final int line,
  final int column, {
  required final bool quoted,
}) {
  new number(int line) : this('$line', line - 1, -1, quoted: false);

  double get centerX => x + width / 2;

  double get centerY => y - 5;

  String get color => switch (text) {
    _ when isNumber => ' number',
    _ when quoted || text == "'" => ' string',
    _ when _keywords.contains(text) => ' keyword',
    _ when RegExp('^[A-Z]').hasMatch(text) => ' type',
    _ => '',
  };

  bool get isNumber => column < 0;

  double get width => text.length * _charWidth;

  double get x => isNumber ? _gutter - width : _left + column * _charWidth;

  double get y => _lineY(line);
}
