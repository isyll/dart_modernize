// Negative: the supertype has a member of the same name, but nothing proves it
// gives the same object, or the call would not fit it.
import 'not_forwarding.dart';

const Shape a = Square.small();
final Shape b = Square.large();
final Shape c = Square.sized(side: 2);
const Shape d = Square.flat();
const Shape e = Square();
const Shape f = Square.unit;
final Shape g = Square.origin;
const Shape h = Square.missing;
const Shape i = Square.only();
final Shape j = Square.unit.half;
