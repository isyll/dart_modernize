// Support library for untyped_list_unnameable. Not asserted on.
class Secret {
  const Secret();
}

class Box<T> {
  const Box(this.value);

  final T value;
}

Secret secret() => const Secret();
