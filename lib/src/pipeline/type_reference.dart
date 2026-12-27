import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';

/// How [element] can be written as a type name in [unit]'s library, or null
/// when no name in scope reaches it.
///
/// A pass that writes a type the source only inferred (`final TripStop(:town)`
/// for a loop over `trip.stops`) cannot assume the bare name works: the type
/// may not be imported at all, may be imported with a prefix (`dap.Scope`),
/// hidden, shadowed by another import of the same name, or private to another
/// library. The name is looked up in the library's own scope first, then
/// through each import prefix. A deferred prefix is skipped, since its types
/// cannot be used in a pattern before the library is loaded.
String? typeNameInScope(ResolvedUnitResult unit, InterfaceElement element) {
  final name = element.name;
  if (name == null || name.isEmpty) return null;

  final fragment = unit.libraryFragment;
  if (fragment.scope.lookup(name).getter == element) return name;

  for (final prefix in fragment.prefixes) {
    if (prefix.fragments.any((f) => f.isDeferred)) continue;
    if (prefix.scope.lookup(name).getter == element) {
      return '${prefix.name}.$name';
    }
  }
  return null;
}

/// How [type] can be written in [unit]'s library, type arguments, record fields
/// and import prefixes included (`pw.Container`, `List<(int, m.Color?)>`), or
/// null when some part of it has no name in scope.
String? typeTextInScope(ResolvedUnitResult unit, DartType type) {
  final suffix = type.nullabilitySuffix == NullabilitySuffix.question
      ? '?'
      : '';
  switch (type) {
    case InterfaceType(:final element, :final typeArguments):
      final name = typeNameInScope(unit, element);
      if (name == null) return null;
      if (typeArguments.isEmpty) return '$name$suffix';
      final arguments = _typeTexts(unit, typeArguments);
      return arguments == null ? null : '$name<${arguments.join(', ')}>$suffix';

    case RecordType(:final positionalFields, :final namedFields):
      final positional = _typeTexts(unit, [
        for (final field in positionalFields) field.type,
      ]);
      final named = _typeTexts(unit, [
        for (final field in namedFields) field.type,
      ]);
      if (positional == null || named == null) return null;
      final fields = [
        ...positional,
        if (named.isNotEmpty)
          '{${[for (final (i, text) in named.indexed) '$text ${namedFields[i].name}'].join(', ')}}',
      ];
      final comma = positional.length == 1 && named.isEmpty ? ',' : '';
      return '(${fields.join(', ')}$comma)$suffix';

    case FunctionType(:final typeParameters, :final formalParameters)
        when typeParameters.isEmpty &&
            formalParameters.every((p) => p.isRequiredPositional):
      final returned = typeTextInScope(unit, type.returnType);
      final parameters = _typeTexts(unit, [
        for (final parameter in formalParameters) parameter.type,
      ]);
      return returned == null || parameters == null
          ? null
          : '$returned Function(${parameters.join(', ')})$suffix';

    case TypeParameterType() || VoidType() || DynamicType() || NeverType():
      return type.getDisplayString();

    default:
      return null;
  }
}

List<String>? _typeTexts(ResolvedUnitResult unit, Iterable<DartType> types) {
  final texts = <String>[];
  for (final type in types) {
    final text = typeTextInScope(unit, type);
    if (text == null) return null;
    texts.add(text);
  }
  return texts;
}
