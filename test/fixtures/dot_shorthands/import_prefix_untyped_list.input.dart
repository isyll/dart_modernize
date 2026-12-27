import 'prefixed_lib.dart' as ph;

void main() {
  final waits = [ph.Timeout(1), ph.Timeout.instant()];
  final pairs = [(ph.Timeout(1), ph.PermissionStatus.granted)];
  final named = [(label: 'a', wait: ph.Timeout(2))];
  print((waits, pairs, named));
}
