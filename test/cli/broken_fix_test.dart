/// Behavioural spec for a `dart fix` change that does not compile.
///
/// A package can ship fixes that move code to another package, the way Flutter
/// points `material.dart` at `material_ui`. When the project does not depend
/// on that package, only the change `dart fix` made is left out: the file
/// keeps everything the other passes did to it.
library;

import 'package:test/test.dart';

import '../support/analysis_helper.dart';
import '../support/cli_harness.dart';

void main() {
  test('a fix that breaks a file does not cost it the other passes', () async {
    final toolkit = createProject(
      pubspec: '''
name: old_ui
environment:
  sdk: ">=3.13.0 <4.0.0"
''',
      files: {
        'lib/old_ui.dart': '''
@Deprecated('Use package:new_ui/new_ui.dart instead.')
library;

enum Side { left, right }

Side flip(Side side) => side == .left ? .right : .left;
''',
        'lib/fix_data.yaml': '''
version: 1
transforms:
  - title: 'Move to new_ui'
    date: 2026-01-01
    library: 'package:old_ui/old_ui.dart'
    changes:
      - kind: 'replacedBy'
        newLibrary: 'package:new_ui/new_ui.dart'
''',
      },
    );
    final project = createProject(
      pubspec:
          '''
$defaultPubspec
dependencies:
  old_ui:
    path: ${toolkit.absolute.path.replaceAll(r'\', '/')}
''',
      files: {
        'lib/app.dart': '''
import 'package:old_ui/old_ui.dart';

String label(String name) => 'Hello, ' + name + '!';

Side start() => flip(Side.left);
''',
      },
    );

    final first = await invokeCli(project, args: const ['--verify']);

    expect(first.exitCode, 0, reason: first.stderr);
    expect(first.read('lib/app.dart'), '''
import 'package:old_ui/old_ui.dart';

String label(String name) => 'Hello, \$name!';

Side start() => flip(.left);
''');
    expect(first.stdout, contains('Left out what dart fix changed in 1 file'));
    expect(first.stdout, contains('package:new_ui/new_ui.dart'));
    expect(first.stderr, isNot(contains('Reverted')));

    final written = first.read('lib/app.dart');
    final second = await invokeCli(project, args: const ['--verify']);
    expect(second.exitCode, 0, reason: second.stderr);
    expect(second.read('lib/app.dart'), written);

    final after = await analyzeProject(project);
    expect(after.output, isNot(contains('error')));
  });
}
