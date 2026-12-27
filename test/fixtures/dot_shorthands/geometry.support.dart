// Shaped like Flutter's geometry classes: the supertype declares the same
// members as the subclass and forwards to them.
abstract class Geometry {
  const Geometry();

  const factory Geometry.all(double value) = Insets.all;

  factory Geometry.circular(double radius) = Insets.circular;

  const factory Geometry.only({double right, double left}) = Insets.only;

  static const Geometry zero = Insets.zero;
}

class Insets extends Geometry {
  const Insets.all(double value) : left = value, right = value;

  Insets.circular(double radius) : this.all(radius);

  const Insets.only({this.left = 0, this.right = 0});

  final double left;
  final double right;

  static const Insets zero = Insets.all(0);
}

class Box {
  const Box({this.padding, this.margin = Insets.zero});

  final Geometry? padding;
  final Geometry margin;
}
