import 'prefixed_lib.dart' as ph;

void main() {
  final waits = <ph.Timeout>[.new(1), .instant()];
  final pairs = <(ph.Timeout, ph.PermissionStatus)>[(.new(1), .granted)];
  final named = <({String label, ph.Timeout wait})>[
    (label: 'a', wait: .new(2)),
  ];
  print((waits, pairs, named));
}
