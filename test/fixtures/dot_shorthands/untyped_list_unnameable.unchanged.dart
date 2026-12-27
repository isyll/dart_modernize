import 'unnameable.dart' show Box, secret;

void main() {
  final boxes = [Box(secret()), Box(secret())];
  print(boxes);
}
