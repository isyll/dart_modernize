// A supertype whose members share a name with the subclass but do not lead to
// the same object, or do not take the same call. Not asserted on.
abstract class Shape {
  const Shape();

  // Redirects to another class.
  const factory Shape.small() = Circle.small;

  // Has a body, so what it returns is not known.
  factory Shape.large() => Square.large();

  // Takes fewer parameters.
  const factory Shape.sized() = Square.sized;

  // Not const, so it cannot be used in a constant.
  factory Shape.flat() = Square.flat;

  // Unnamed on the subclass side.
  const factory Shape.square() = Square;

  // Another value.
  static const Shape unit = Circle.small();

  // Not a constant.
  static Shape get origin => Square.origin;
}

class Circle extends Shape {
  const Circle.small();
}

class Square extends Shape {
  const Square();
  const Square.small();
  const Square.large();
  const Square.sized({int side = 1});
  const Square.flat();
  const Square.only();

  final int side = 1;

  Square get half => this;

  static const Square unit = Square();
  static const Square origin = Square();
  static const Square missing = Square();
}
