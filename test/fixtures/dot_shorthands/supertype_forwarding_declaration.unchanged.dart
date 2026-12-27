// Negative: inside the supertype, `= .zero` would define the constant by itself.
abstract class Geometry {
  const Geometry();

  static const Geometry zero = Insets.zero;
}

class Insets extends Geometry {
  const Insets(this.value);

  final double value;

  static const zero = Insets(0);
}
