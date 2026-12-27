import 'geometry.dart';
import 'geometry.dart' as g;

const box = Box(padding: Insets.all(8), margin: Insets.zero);

Box build({required bool wide}) => Box(
  padding: wide ? Insets.circular(20) : const Insets.only(left: 4),
  margin: g.Insets.zero,
);

Geometry field = Insets.zero;

Geometry pick(int n) => switch (n) {
  0 => Insets.zero,
  _ => g.Insets.all(2),
};

bool isZero(Geometry g) => g == Insets.zero;
