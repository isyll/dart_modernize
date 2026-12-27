import 'geometry.dart';
import 'geometry.dart' as g;

const box = Box(padding: .all(8), margin: .zero);

Box build({required bool wide}) =>
    .new(padding: wide ? .circular(20) : const .only(left: 4), margin: .zero);

Geometry field = .zero;

Geometry pick(int n) => switch (n) {
  0 => .zero,
  _ => .all(2),
};

bool isZero(Geometry g) => g == .zero;
