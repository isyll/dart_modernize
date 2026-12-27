import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';

import '../../engine/source_edit.dart';
import '../transformation.dart';
import '../type_reference.dart';

/// Collapses a redundant type name into a dot shorthand, when the context type
/// already says what the type is.
///
///     final Color c = Color.blue;    ->  final Color c = .blue;
///     Handler h = Handler.empty();   ->  Handler h = .empty();
///     Foo f = Foo();                 ->  Foo f = .new();
///
/// A type reached through an import prefix (`p.Foo(...)`) collapses the same
/// way, dropping the whole qualifier.
///
/// The rule is always the same: the context type at that position has to be
/// exactly the type being named, so the shorthand resolves to the same element
/// and the static type does not change. Context is read per position: typed
/// variables and fields, default values, assignment targets, return and `yield`
/// types, argument slots, collection elements, record fields, the right side of
/// `==`, either side of `??`, switch cases and patterns.
///
/// Nothing happens where the context is not exact: `var`, `dynamic`, `Object`,
/// an inferred type variable, or the left of `==`.
///
/// A supertype counts only when it declares a member of the same name that
/// leads to the very same object, as Flutter's geometry classes do:
/// `alignment: Alignment.centerLeft` becomes `.centerLeft` because
/// `AlignmentGeometry.centerLeft` is a constant with the same value, and
/// `borderRadius: BorderRadius.circular(8)` becomes `.circular(8)` because
/// `BorderRadiusGeometry.circular` redirects to it.
///
/// The head of a chain counts too. In `DateTime.now().toUtc()` the head is
/// checked against the context of the whole chain, so
/// `expiry.difference(DateTime.now().toUtc())` becomes `.difference(.now()…)`.
/// Only the leftmost target inherits that context, and each edit still checks
/// its own type, so a selector that changes the type blocks the collapse.
///
/// An explicit `<...>` on a generic call pins its type variables, which gives
/// the arguments a real context: `sl.registerSingleton<Foo>(Foo())` becomes
/// `sl.registerSingleton<Foo>(.new())`. The same holds inside a closure passed
/// to such a call. Without the `<...>` the type is inferred from that very
/// argument, so collapsing it would leave nothing to infer from.
///
/// Records resolve field by field against their own context type. For a list of
/// records with no element type, the record type is hoisted onto the literal
/// (`<(Foo, String)>[...]`) so the fields have something to resolve against.
/// A record returned from an `async` function is the exception: its context is
/// `FutureOr<(...)>`, which gives its fields no context at all.
///
/// The elements of a collection passed to a generic call without `<...>`
/// (`ISetConst({Speed.bullet})`) have no context either, since the call infers
/// its type arguments from them.
///
/// With [constructors] off (the `constructors: false` setting), constructor
/// calls stay written out (`InputDecoration(...)`), while static members and
/// enum values still collapse.
final class DotShorthands implements Transformation {
  const DotShorthands({required this.enabled, this.constructors = true});

  @override
  final bool enabled;

  /// Whether `Foo(...)` may become `.new(...)`.
  final bool constructors;

  @override
  String get name => 'dot-shorthands';

  @override
  Future<List<SourceEdit>> editsFor(ResolvedUnitResult unit) async {
    final visitor = _DotShorthandsVisitor(unit, constructors: constructors);
    unit.unit.accept(visitor);
    return visitor.edits;
  }
}

class _DotShorthandsVisitor(
  final ResolvedUnitResult unit, {
  required final bool constructors,
}) extends RecursiveAstVisitor<void> {
  final edits = <SourceEdit>[];

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final context = _contextType(node);
    if (context != null) {
      final edit = _constructorEdit(node, context);
      if (edit != null) edits.add(edit);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitListLiteral(ListLiteral node) {
    _annotateInferredList(node);
    super.visitListLiteral(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final context = _contextType(node);
    if (context != null) {
      final edit = _staticMethodEdit(node, context);
      if (edit != null) edits.add(edit);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    final context = _contextType(node);
    if (context != null) {
      final edit = _staticMemberEdit(node, context);
      if (edit != null) edits.add(edit);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    final context = _contextType(node);
    if (context != null) {
      final edit = _prefixedStaticMemberEdit(node, context);
      if (edit != null) edits.add(edit);
    }
    super.visitPropertyAccess(node);
  }

  /// When a list literal has no element type to fall back on (no explicit
  /// `<T>` and no downward context), collapsing its elements to shorthands
  /// would leave the compiler nothing to resolve against. If any element would
  /// collapse, make the inferred element type explicit (`<T>[...]`) so the
  /// shorthands stay valid.
  void _annotateInferredList(ListLiteral node) {
    if (node.typeArguments != null) return;

    final downward = _contextType(node);
    if (downward is InterfaceType &&
        (downward.isDartCoreList || downward.isDartCoreSet)) {
      return;
    }

    final inferred = node.staticType;
    if (inferred is! InterfaceType || inferred.typeArguments.length != 1) {
      return;
    }
    final elementType = inferred.typeArguments.first;

    // A record element type is hoisted only when every field is precise, so the
    // display string reproduces the static type exactly and the field shorthands
    // have a real context to resolve against (matching [_recordFieldContext]).
    if (elementType is RecordType && !_isPreciseRecordType(elementType)) return;

    if (!_anyElementCollapses(node.elements, elementType)) return;

    final typeText = typeTextInScope(unit, elementType);
    if (typeText == null) return;

    edits.add(
      .new(
        offset: node.leftBracket.offset,
        length: 0,
        replacement: '<$typeText>',
      ),
    );
  }

  /// Whether any element in [elements] (recursing into ForElement/IfElement
  /// bodies) would collapse to a shorthand given [elementType] as context.
  bool _anyElementCollapses(
    Iterable<CollectionElement> elements,
    DartType elementType,
  ) {
    for (final e in elements) {
      if (e is Expression && _wouldCollapse(e, elementType)) return true;
      if (e is ForElement && _anyElementCollapses([e.body], elementType)) {
        return true;
      }
      if (e is IfElement) {
        if (_anyElementCollapses([e.thenElement], elementType)) return true;
        final elseEl = e.elseElement;
        if (elseEl != null && _anyElementCollapses([elseEl], elementType)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Whether any field of [record] would collapse to a shorthand, given [type]
  /// as the record's context type. Positional fields are matched by index,
  /// named fields by name; nested record fields recurse through [_wouldCollapse].
  bool _anyRecordFieldCollapses(RecordLiteral record, RecordType type) {
    if (!_isPreciseRecordType(type)) return false;

    var index = 0;
    for (final field in record.fields) {
      final DartType? fieldContext;
      if (field is RecordLiteralNamedField) {
        fieldContext = _namedFieldType(type, field.name.lexeme);
      } else {
        final positional = type.positionalFields;
        fieldContext = index < positional.length
            ? positional[index].type
            : null;
        index++;
      }
      if (fieldContext != null &&
          _wouldCollapse(field.fieldExpression, fieldContext)) {
        return true;
      }
    }
    return false;
  }

  /// Context type for an argument from the parameter slot it binds to.
  DartType? _argumentContext(Argument argument) {
    final parameter = argument.correspondingParameter;
    if (parameter == null) return null;

    // A type variable of the invoked generic itself is solved *from* the
    // arguments, so it offers no downward context, not even nested in the
    // parameter type: `ISetConst<T>(Set<T> set)` called as `ISetConst({...})`
    // infers `T` from the set's elements, so they have nothing to resolve
    // against. A type variable of the enclosing class is already fixed by the
    // receiver, so keep going.
    final typeParameters = _invokedTypeParameters(argument);
    if (typeParameters.isNotEmpty &&
        _mentionsAny(parameter.baseElement.type, typeParameters.toSet())) {
      return null;
    }
    return parameter.type;
  }

  /// Whether [closure]'s return type is still inferred *from* this closure by
  /// the call it is an argument to: a generic call with no explicit `<...>`
  /// whose factory parameter returns a type variable. In
  /// `sl.registerLazySingleton<Foo>(() => Foo())` the `<Foo>` pins the return
  /// type, so the body collapses safely; in `xs.map((x) => Foo(x))` the element
  /// type is inferred from the closure, so collapsing `Foo(x)` to `.new(x)`
  /// would leave nothing to infer it from.
  ///
  /// The check does not try to match the exact type variable against the
  /// invoked element, because the two views differ for methods like
  /// `Iterable.map`. Any type variable in the return type, with no explicit
  /// `<...>`, counts. That skips a few cases it could have handled, but never
  /// rewrites one it should not.
  bool _closureReturnInfersTypeArgument(FunctionExpression closure) {
    final parent = closure.parent;
    final Argument argument;
    if (parent is ArgumentList) {
      argument = closure;
    } else if (parent is NamedArgument &&
        identical(parent.argumentExpression, closure)) {
      argument = parent;
    } else {
      return false;
    }

    final argumentList = argument.parent;
    if (argumentList is! ArgumentList) return false;

    // Explicit `<...>` pins the type variables, so the closure body is safe.
    final invocation = argumentList.parent;
    final explicitTypeArguments = switch (invocation) {
      MethodInvocation() => invocation.typeArguments != null,
      InstanceCreationExpression() =>
        invocation.constructorName.type.typeArguments != null,
      _ => false,
    };
    if (explicitTypeArguments) return false;

    // No explicit `<...>`: if the factory parameter's own return type mentions
    // a type variable, the call infers it from this closure, so leave the body.
    final baseType = argument.correspondingParameter?.baseElement.type;
    return baseType is FunctionType &&
        _typeContainsTypeParameter(baseType.returnType);
  }

  /// `TypeName(...)` / `TypeName.named(...)` → `.new(...)` / `.named(...)`.
  SourceEdit? _constructorEdit(
    InstanceCreationExpression node,
    DartType context,
  ) {
    if (!constructors) return null;
    final written = node.staticType;
    if (written == null) return null;
    if (!_sameType(context, written) && !_supertypeRedirectsTo(node, context)) {
      return null;
    }

    final constructorName = node.constructorName;
    final name = constructorName.name;
    final replacement = name == null ? '.new' : '.${name.name}';

    // `const` is preserved (`const .new(...)`); a redundant `new` is dropped.
    final keyword = node.keyword;
    final start = (keyword != null && keyword.lexeme == 'new')
        ? keyword.offset
        : constructorName.offset;
    return .new(
      offset: start,
      length: constructorName.end - start,
      replacement: replacement,
    );
  }

  /// Declared type of the field named in [initializer], resolved via the
  /// field element that the initializer's field-name identifier binds to.
  DartType? _constructorFieldType(ConstructorFieldInitializer initializer) {
    final element = initializer.fieldName.element;
    return element is FieldElement ? element.type : null;
  }

  /// The static context type at [node]'s position, or null when it cannot be
  /// derived precisely enough to guarantee a safe rewrite.
  DartType? _contextType(Expression node) {
    final parent = node.parent;
    switch (parent) {
      // `Type x = node` / `final Type f = node`.
      case VariableDeclaration() when identical(parent.initializer, node):
        final list = parent.parent;
        return list is VariableDeclarationList ? list.type?.type : null;

      // `Type param = node` default value in a formal parameter list: the
      // parameter's own type. The element's type is used (not the written
      // annotation) so a field/super formal (`this.color = node`) whose type
      // comes from the field is covered too.
      case FormalParameterDefaultClause() when identical(parent.value, node):
        final owner = parent.parent;
        return owner is FormalParameter
            ? owner.declaredFragment?.element.type
            : null;

      // `target = node` (plain assignment): the static type written to target.
      // Compound (`+=`) and `??=` are excluded; their context is less direct.
      case AssignmentExpression()
          when identical(parent.rightHandSide, node) &&
              parent.operator.lexeme == '=':
        return parent.writeType;

      // `return node;`
      case ReturnStatement():
        return _enclosingReturnType(parent);

      // `Type f() => node;`
      case ExpressionFunctionBody() when identical(parent.expression, node):
        return _enclosingReturnType(parent);

      // `yield node;` in a generator: the element type of the produced sequence.
      // `yield* node` is excluded because it yields a whole sequence, not one
      // element.
      case YieldStatement()
          when identical(parent.expression, node) && parent.star == null:
        return _enclosingYieldType(parent);

      // `a == node` / `a != node`: only the right operand has a context type.
      case BinaryExpression()
          when (parent.operator.lexeme == '==' ||
                  parent.operator.lexeme == '!=') &&
              identical(parent.rightOperand, node):
        return parent.leftOperand.staticType;

      // `node ?? b` / `a ?? node`: both operands of `??` take the whole `??`
      // expression's own context type. Dart infers the left operand with the
      // nullable form of that type, but the shorthand edits only use its
      // element, so the same context is returned for either side. (Contrast
      // `==`/`!=` above, where only the right operand has a context.)
      case BinaryExpression()
          when parent.operator.lexeme == '??' &&
              (identical(parent.leftOperand, node) ||
                  identical(parent.rightOperand, node)):
        return _contextType(parent);

      // Positional argument.
      case ArgumentList():
        return _argumentContext(node);

      // Named argument `label: node`.
      case NamedArgument() when identical(parent.argumentExpression, node):
        return _argumentContext(parent);

      // A branch of a `?:` conditional: takes the conditional's own context.
      case ConditionalExpression()
          when identical(parent.thenExpression, node) ||
              identical(parent.elseExpression, node):
        return _contextType(parent);

      // Head of a selector chain: `node.method(...)`, `node.getter`,
      // `node[index]`, `node!`. A dot-shorthand head resolves against the
      // context type of the whole chain, so climb to the enclosing selector and
      // take its context. Recursion carries it up an arbitrarily long chain to
      // wherever it ends. The per-edit checks still require the head's own
      // referenced type to equal that context, so a selector that changes the
      // type (`int.parse(s).toDouble()` in a `num` context) blocks the collapse.
      case MethodInvocation() when identical(parent.target, node):
        return _contextType(parent);
      case PropertyAccess() when identical(parent.target, node):
        return _contextType(parent);
      case IndexExpression() when identical(parent.target, node):
        return _contextType(parent);
      case PostfixExpression()
          when parent.operator.lexeme == '!' && identical(parent.operand, node):
        return _contextType(parent);

      // `pattern => node` in a switch expression: takes the switch's context.
      case SwitchExpressionCase() when identical(parent.expression, node):
        final switchExpr = parent.parent;
        return switchExpr is SwitchExpression ? _contextType(switchExpr) : null;

      // `case node:` in a switch statement: the scrutinee's type.
      case ConstantPattern() when identical(parent.expression, node):
        return _patternMatchedType(parent);

      // List element.
      case ListLiteral():
        return _listElementType(parent);

      // Set element.
      case SetOrMapLiteral():
        final type = _contextType(parent);
        return type is InterfaceType &&
                type.isDartCoreSet &&
                type.typeArguments.length == 1
            ? type.typeArguments.first
            : null;

      // Map key / value (climb through any control-flow wrappers).
      case MapLiteralEntry():
        var ancestor = parent.parent;
        while (ancestor is ForElement || ancestor is IfElement) {
          ancestor = ancestor!.parent;
        }
        if (ancestor is! SetOrMapLiteral) return null;
        final types = _mapTypes(ancestor);
        if (types == null) return null;
        if (identical(parent.value, node)) return types.value;
        if (identical(parent.key, node)) return types.key;
        return null;

      // Element that is the body of a for-collection-element.
      case ForElement() when identical(parent.body, node):
        return _enclosingCollectionElementType(parent);

      // Element that is a branch of an if-collection-element.
      case IfElement()
          when identical(parent.thenElement, node) ||
              identical(parent.elseElement, node):
        return _enclosingCollectionElementType(parent);

      // `_field = node` in a constructor initializer list.
      case ConstructorFieldInitializer()
          when identical(parent.expression, node):
        return _constructorFieldType(parent);

      // Field of a record literal. A positional field's expression is itself
      // the RecordLiteralField, so its parent is the record; a named field's
      // expression is wrapped, so its parent is the RecordLiteralNamedField.
      case RecordLiteral():
        return _recordFieldContext(parent, node);
      case RecordLiteralNamedField()
          when identical(parent.fieldExpression, node):
        final record = parent.parent;
        return record is RecordLiteral
            ? _recordFieldContext(record, node)
            : null;

      default:
        return null;
    }
  }

  /// Climbs through nested ForElement/IfElement wrappers to the nearest
  /// enclosing ListLiteral or SetOrMapLiteral and returns its element type.
  DartType? _enclosingCollectionElementType(CollectionElement element) {
    var current = element.parent;
    while (current is ForElement || current is IfElement) {
      current = current!.parent;
    }
    if (current is ListLiteral) return _listElementType(current);
    if (current is SetOrMapLiteral) {
      final downward = _contextType(current);
      if (downward is InterfaceType &&
          downward.isDartCoreSet &&
          downward.typeArguments.length == 1) {
        return downward.typeArguments.first;
      }
      final explicit = current.typeArguments;
      if (explicit != null && explicit.arguments.length == 1) {
        return explicit.arguments.first.type;
      }
    }
    return null;
  }

  /// The value type a `return e;` or `=> e` produces in the enclosing function.
  ///
  /// For a sync function it is the declared return type. For an `async` function
  /// it is `T` from a `Future<T>` return type. For a factory constructor it is
  /// the class's own type. A closure has no declared return type, so its context
  /// comes from the function type it is written against (e.g. the `T Function()`
  /// a factory argument expects), unless that return type is a type variable the
  /// enclosing call still infers from this very closure (see
  /// [_closureReturnInfersTypeArgument]). Generators give null.
  DartType? _enclosingReturnType(AstNode from) {
    AstNode? current = from;
    while (current != null && current is! FunctionBody) {
      current = current.parent;
    }
    if (current is! FunctionBody) return null;
    if (current.isGenerator) return null;

    final owner = current.parent;
    final DartType? declared;
    if (owner is MethodDeclaration) {
      declared = owner.returnType?.type;
    } else if (owner is FunctionExpression) {
      final grandparent = owner.parent;
      if (grandparent is FunctionDeclaration) {
        declared = grandparent.returnType?.type;
      } else if (_closureReturnInfersTypeArgument(owner)) {
        declared = null;
      } else {
        final contextType = _contextType(owner);
        declared = contextType is FunctionType ? contextType.returnType : null;
      }
    } else if (owner is ConstructorDeclaration &&
        owner.factoryKeyword != null) {
      // A factory constructor's `return e;` / `=> e` produces the class's own
      // type (the constructor's return type). Generative constructors cannot
      // return a value, so only factories reach here.
      declared = owner.declaredFragment?.element.returnType;
    } else {
      declared = null;
    }
    if (declared == null) return null;

    if (current.isAsynchronous) {
      return declared is InterfaceType &&
              declared.isDartAsyncFuture &&
              declared.typeArguments.length == 1
          ? declared.typeArguments.first
          : null;
    }
    return declared;
  }

  /// The element type a `yield e;` produces: `T` from the enclosing generator's
  /// `Iterable<T>` (`sync*`) or `Stream<T>` (`async*`) return type. Null when the
  /// return type is not a single-argument sequence of the expected kind, or the
  /// generator's return type is inferred (a closure).
  DartType? _enclosingYieldType(YieldStatement statement) {
    AstNode? current = statement;
    while (current != null && current is! FunctionBody) {
      current = current.parent;
    }
    if (current is! FunctionBody || !current.isGenerator) return null;

    final owner = current.parent;
    final DartType? declared;
    if (owner is MethodDeclaration) {
      declared = owner.returnType?.type;
    } else if (owner is FunctionExpression &&
        owner.parent is FunctionDeclaration) {
      declared = (owner.parent as FunctionDeclaration).returnType?.type;
    } else {
      declared = null;
    }
    if (declared is! InterfaceType || declared.typeArguments.length != 1) {
      return null;
    }

    final matches = current.isAsynchronous
        ? declared.isDartAsyncStream
        : declared.isDartCoreIterable;
    return matches ? declared.typeArguments.first : null;
  }

  /// Type parameters of the generic element being invoked at [argument]'s call
  /// that are still solved *from* the arguments, i.e. only when the call has no
  /// explicit `<...>`. With explicit type arguments the variables are already
  /// fixed, so a parameter typed by one offers a real downward context and its
  /// argument is safe to collapse.
  List<TypeParameterElement> _invokedTypeParameters(Argument argument) {
    final argumentList = argument.parent;
    if (argumentList is! ArgumentList) return const [];
    final invocation = argumentList.parent;
    // A generic method with no explicit `<...>` infers its type arguments from
    // its own arguments, so a parameter typed by one of those variables offers
    // no downward context (collapsing it would erase the only thing the type
    // could be inferred from). With explicit `<...>` the type is fixed.
    if (invocation is MethodInvocation && invocation.typeArguments == null) {
      final element = invocation.methodName.element;
      if (element is ExecutableElement) return element.typeParameters;
    }
    // The same reasoning for a constructor invoked without explicit `<...>`.
    if (invocation is InstanceCreationExpression &&
        invocation.constructorName.type.typeArguments == null) {
      final cls = invocation.constructorName.element?.enclosingElement;
      if (cls is InterfaceElement) return cls.typeParameters;
    }
    return const [];
  }

  /// Whether every field type of [type] is precise enough that hoisting the
  /// record's display string reproduces the static type exactly and each field
  /// shorthand has a concrete context. Rejects a field (anywhere in the record,
  /// recursively) that no shorthand could ever resolve against.
  bool _isPreciseRecordType(RecordType type) {
    for (final field in type.positionalFields) {
      if (!_isPreciseType(field.type)) return false;
    }
    for (final field in type.namedFields) {
      if (!_isPreciseType(field.type)) return false;
    }
    return true;
  }

  /// Whether [type] is a fully resolved, precise type (see [_isPreciseRecordType]
  /// for why this matters). Rejects the same catch-all/unresolved types the pass
  /// never rewrites against elsewhere (`dynamic`, `Object`, `Null`, an inferred
  /// type variable, an invalid type). Descends into record fields and interface
  /// type arguments.
  bool _isPreciseType(DartType type) {
    if (type is DynamicType || type is InvalidType) return false;
    if (type is TypeParameterType) return false;
    if (type.isDartCoreNull || type.isDartCoreObject) return false;
    if (type is RecordType) return _isPreciseRecordType(type);
    if (type is InterfaceType) {
      for (final argument in type.typeArguments) {
        if (!_isPreciseType(argument)) return false;
      }
    }
    return true;
  }

  bool _isStaticMember(Element? element) => switch (element) {
    FieldElement(:final isStatic) => isStatic,
    GetterElement(:final isStatic) => isStatic,
    MethodElement(:final isStatic) => isStatic,
    _ => false,
  };

  /// Element type of a list literal: downward context, else explicit `<T>`,
  /// else the type inferred from its own elements, as long as it can be written
  /// in this file: [_annotateInferredList] has to spell it out.
  DartType? _listElementType(ListLiteral list) {
    final downward = _contextType(list);
    if (downward is InterfaceType &&
        (downward.isDartCoreList || downward.isDartCoreSet) &&
        downward.typeArguments.length == 1) {
      return downward.typeArguments.first;
    }

    final explicit = list.typeArguments;
    if (explicit != null && explicit.arguments.length == 1) {
      return explicit.arguments.first.type;
    }

    final inferred = list.staticType;
    if (inferred is! InterfaceType || inferred.typeArguments.length != 1) {
      return null;
    }
    final elementType = inferred.typeArguments.first;
    return typeTextInScope(unit, elementType) == null ? null : elementType;
  }

  /// Key/value types of a map literal when they are known from a downward
  /// context or explicit `<K, V>`; null otherwise (no inference fallback).
  ({DartType key, DartType value})? _mapTypes(SetOrMapLiteral map) {
    final downward = _contextType(map);
    if (downward is InterfaceType &&
        downward.isDartCoreMap &&
        downward.typeArguments.length == 2) {
      return (key: downward.typeArguments[0], value: downward.typeArguments[1]);
    }

    final explicit = map.typeArguments;
    if (explicit != null && explicit.arguments.length == 2) {
      final key = explicit.arguments[0].type;
      final value = explicit.arguments[1].type;
      if (key != null && value != null) return (key: key, value: value);
    }
    return null;
  }

  /// The type of the named field called [name] in [type], or null if absent.
  DartType? _namedFieldType(RecordType type, String name) {
    for (final field in type.namedFields) {
      if (field.name == name) return field.type;
    }
    return null;
  }

  /// The type a [field] of an object or record pattern matches against: the
  /// static type of the value destructured into that field. This is the
  /// getter's type for an object pattern and the field type for a record
  /// pattern, computed uniformly from the field sub-pattern's matched value.
  DartType? _patternFieldType(PatternField field) =>
      field.pattern.matchedValueType;

  /// The matched value's type for a constant pattern in a `switch`. A constant
  /// that is a *field* of an object or record pattern
  /// (`NetworkException(kind: NetworkFailureKind.timeout)`) matches that field,
  /// so its context is the field's type. Otherwise the constant matches the
  /// scrutinee directly, whether in a `case <pattern>:` statement or a
  /// `<pattern> =>` expression arm.
  ///
  /// Walks up through `||`/`&&` and parentheses so a constant inside a combined
  /// pattern (`A || B`) resolves against the same target as the whole pattern.
  DartType? _patternMatchedType(ConstantPattern pattern) {
    var node = pattern.parent;
    while (node is LogicalOrPattern ||
        node is LogicalAndPattern ||
        node is ParenthesizedPattern) {
      node = node!.parent;
    }

    if (node is PatternField) return _patternFieldType(node);
    if (node is! GuardedPattern) return null;

    final caseNode = node.parent;
    if (caseNode is SwitchPatternCase) {
      final statement = caseNode.parent;
      return statement is SwitchStatement
          ? statement.expression.staticType
          : null;
    }
    if (caseNode is SwitchExpressionCase) {
      final switchExpr = caseNode.parent;
      return switchExpr is SwitchExpression
          ? switchExpr.expression.staticType
          : null;
    }
    return null;
  }

  /// `prefix.TypeName.staticField` / `prefix.EnumName.value` → `.staticField` /
  /// `.value`, where `prefix` is an import prefix. Written through the prefix a
  /// static access is a [PropertyAccess] (`(prefix.TypeName).member`) rather
  /// than the [PrefixedIdentifier] that [_staticMemberEdit] handles, so it needs
  /// its own edit. The whole `prefix.TypeName` target is dropped, leaving the
  /// `.member` that follows.
  SourceEdit? _prefixedStaticMemberEdit(PropertyAccess node, DartType context) {
    final target = node.target;
    if (target is! PrefixedIdentifier) return null;
    if (target.prefix.element is! PrefixElement) return null;

    final type = target.identifier.element;
    if (type is! InterfaceElement) return null;

    final member = node.propertyName.element;
    if (!_isStaticMember(member)) return null;

    if (context is! InterfaceType) return null;
    if (context.element != type &&
        !_supertypeHasSameConstant(node, member, context)) {
      return null;
    }

    return .new(offset: target.offset, length: target.length, replacement: '');
  }

  /// Context type for the field of [record] whose value expression is [node]:
  /// the matching field of the record's own (precise) context type. Positional
  /// fields match by index, named fields by name. Returns null when the record's
  /// context type is not a precise record type, so an imprecise record neither
  /// shortens its fields nor is hoisted (see [_annotateInferredList]).
  DartType? _recordFieldContext(RecordLiteral record, Expression node) {
    if (_isAsyncReturnValue(record)) return null;
    final recordType = _contextType(record);
    if (recordType is! RecordType || !_isPreciseRecordType(recordType)) {
      return null;
    }

    var index = 0;
    for (final field in record.fields) {
      final isNamed = field is RecordLiteralNamedField;
      if (identical(field.fieldExpression, node)) {
        if (isNamed) return _namedFieldType(recordType, field.name.lexeme);
        final positional = recordType.positionalFields;
        return index < positional.length ? positional[index].type : null;
      }
      if (!isNamed) index++;
    }
    return null;
  }

  /// Whether [expression] is the value of a `return` or `=>` in an `async`
  /// body, directly or as a branch of `?:` or an operand of `??`.
  ///
  /// The language gives such a value the context `FutureOr<T>`. A dot
  /// shorthand right there still resolves, because the shorthand rule unwraps
  /// `FutureOr`, but inference does not push `FutureOr<(A, B)>` into the
  /// fields of a record literal: they get no context at all.
  bool _isAsyncReturnValue(Expression expression) {
    AstNode node = expression;
    var parent = node.parent;
    while (parent is ParenthesizedExpression ||
        (parent is ConditionalExpression &&
            !identical(parent.condition, node)) ||
        (parent is BinaryExpression && parent.operator.lexeme == '??')) {
      node = parent!;
      parent = node.parent;
    }
    final FunctionBody? body;
    if (parent is ReturnStatement) {
      body = parent.thisOrAncestorOfType<FunctionBody>();
    } else if (parent is ExpressionFunctionBody) {
      body = parent;
    } else {
      return false;
    }
    return body != null && body.isAsynchronous && !body.isGenerator;
  }

  /// Whether [type] mentions any of [parameters], anywhere in its structure.
  bool _mentionsAny(DartType type, Set<TypeParameterElement> parameters) {
    if (type is TypeParameterType) return parameters.contains(type.element);
    if (type is InterfaceType) {
      return type.typeArguments.any((t) => _mentionsAny(t, parameters));
    }
    if (type is FunctionType) {
      return _mentionsAny(type.returnType, parameters) ||
          type.formalParameters.any((p) => _mentionsAny(p.type, parameters));
    }
    if (type is RecordType) {
      return type.positionalFields.any(
            (f) => _mentionsAny(f.type, parameters),
          ) ||
          type.namedFields.any((f) => _mentionsAny(f.type, parameters));
    }
    return false;
  }

  /// Whether two record types are the same: equal record nullability, the same
  /// number of positional fields whose types are pairwise [_sameType], and the
  /// same set of named fields (matched by name, never by position) whose types
  /// are [_sameType].
  bool _sameRecordType(RecordType context, RecordType written) {
    if (context.nullabilitySuffix != written.nullabilitySuffix) return false;

    final cp = context.positionalFields;
    final wp = written.positionalFields;
    if (cp.length != wp.length) return false;
    for (var i = 0; i < cp.length; i++) {
      if (!_sameType(cp[i].type, wp[i].type)) return false;
    }

    final cn = context.namedFields;
    final wn = written.namedFields;
    if (cn.length != wn.length) return false;
    for (final field in cn) {
      final other = _namedFieldType(written, field.name);
      if (other == null || !_sameType(field.type, other)) return false;
    }
    return true;
  }

  /// Whether [context] and [written] denote the same type: the same interface
  /// type (same element and type arguments, ignoring nullability), the same
  /// record type (see [_sameRecordType]), or the same type variable. The type
  /// variable case matters inside a generic member, where both the context and
  /// the written type refer to the enclosing `<T>` (e.g. `Result<T>` returned
  /// from a `Future<Result<T>>` method); without it those never match.
  bool _sameType(DartType context, DartType written) {
    if (context is RecordType && written is RecordType) {
      return _sameRecordType(context, written);
    }
    if (context is TypeParameterType && written is TypeParameterType) {
      return context.element == written.element;
    }
    if (context is! InterfaceType || written is! InterfaceType) return false;
    if (context.element != written.element) return false;
    final a = context.typeArguments;
    final b = written.typeArguments;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameType(a[i], b[i])) return false;
    }
    return true;
  }

  /// Whether [node] is what a selector is applied to (`node.x`, `node[i]`,
  /// `node!`). Going through a supertype there would change the type the
  /// selector sees.
  bool _isSelectorTarget(Expression node) => switch (node.parent) {
    MethodInvocation(:final target) => identical(target, node),
    PropertyAccess(:final target) => identical(target, node),
    IndexExpression(:final target) => identical(target, node),
    PostfixExpression() => true,
    _ => false,
  };

  /// Whether [node] sits inside the declaration of [element]. There
  /// `static const Base zero = Sub.zero;` would become `= .zero`, a constant
  /// defined by itself.
  bool _isInside(Expression node, InterfaceElement element) =>
      node
          .thisOrAncestorOfType<ClassDeclaration>()
          ?.declaredFragment
          ?.element ==
      element;

  /// Whether both constructors take the same parameters, so any call to one is
  /// a valid call to the other.
  bool _sameParameters(ConstructorElement a, ConstructorElement b) {
    final left = a.formalParameters;
    final right = b.formalParameters;
    if (left.length != right.length) return false;
    for (final (index, parameter) in left.indexed) {
      final other = parameter.isNamed
          ? right
                .where((p) => p.isNamed && p.name == parameter.name)
                .firstOrNull
          : right[index];
      if (other == null ||
          other.isNamed != parameter.isNamed ||
          other.isRequired != parameter.isRequired ||
          other.type != parameter.type) {
        return false;
      }
    }
    return true;
  }

  /// Whether [context], a supertype of the class [member] belongs to, declares
  /// a constant of the same name with the same value.
  bool _supertypeHasSameConstant(
    Expression node,
    Element? member,
    InterfaceType context,
  ) {
    if (_isSelectorTarget(node) || _isInside(node, context.element)) {
      return false;
    }
    final written = member is GetterElement ? member.variable : member;
    if (written is! FieldElement || !written.isConst) return false;
    final name = written.name;
    if (name == null || written.isPrivate) return false;

    final declared = context.element.getField(name);
    if (declared == null || !declared.isStatic || !declared.isConst) {
      return false;
    }
    final value = written.computeConstantValue();
    return value != null && value == declared.computeConstantValue();
  }

  /// Whether [context], a supertype of the class [node] creates, declares a
  /// factory of the same name that redirects to the constructor [node] calls.
  ///
  /// An unnamed constructor never counts: `.new('a')` for `ValueKey('a')` in a
  /// `Key` context would hide which class is created.
  bool _supertypeRedirectsTo(
    InstanceCreationExpression node,
    DartType context,
  ) {
    if (_isSelectorTarget(node)) return false;
    final written = node.constructorName.element;
    final name = node.constructorName.name?.name;
    if (written == null || name == null || written.isPrivate) return false;
    if (context is! InterfaceType || context.typeArguments.isNotEmpty) {
      return false;
    }
    if (written.enclosingElement.typeParameters.isNotEmpty) return false;
    if (_isInside(node, context.element)) return false;

    final declared = context.element.getNamedConstructor(name);
    return declared != null &&
        declared.redirectedConstructor == written &&
        (declared.isConst || !node.isConst) &&
        _sameParameters(declared, written);
  }

  /// `TypeName.staticField` / `EnumName.value` → `.staticField` / `.value`.
  ///
  /// A generic owner (`Foo<T>.staticField`) is fine: a static member never uses
  /// the class type arguments, and the collapse resolves against the context
  /// type's element, which the check below pins to the same class.
  SourceEdit? _staticMemberEdit(PrefixedIdentifier node, DartType context) {
    final prefix = node.prefix.element;
    if (prefix is! InterfaceElement) return null;

    final member = node.identifier.element;
    if (!_isStaticMember(member)) return null;

    if (context is! InterfaceType) return null;
    if (context.element != prefix &&
        !_supertypeHasSameConstant(node, member, context)) {
      return null;
    }

    // Drop the leading `TypeName`, keeping the `.member` that follows.
    return .new(
      offset: node.prefix.offset,
      length: node.prefix.length,
      replacement: '',
    );
  }

  /// `TypeName.staticMethod(...)` → `.staticMethod(...)`.
  ///
  /// A generic owner (`WidgetStateProperty.resolveWith(...)`) is fine: a static
  /// method never uses the class type arguments, and the collapse resolves
  /// against the context type's element, which the check below pins to the same
  /// class. The method's own type variables are still inferred from the same
  /// arguments and downward context as before.
  SourceEdit? _staticMethodEdit(MethodInvocation node, DartType context) {
    final target = node.target;
    if (target == null) return null;

    final targetType = _typeReference(target);
    if (targetType == null) return null;

    final method = node.methodName.element;
    if (method is! MethodElement || !method.isStatic) return null;

    if (context is! InterfaceType || context.element != targetType) return null;

    // Drop the leading `TypeName`, keeping the `.method(...)` that follows.
    return .new(offset: target.offset, length: target.length, replacement: '');
  }

  /// Whether [type] is, or structurally contains, a type parameter. Descends
  /// interface type arguments, function return/parameter types, and record
  /// fields; a type parameter is a leaf (its bound is not followed), so this
  /// always terminates.
  bool _typeContainsTypeParameter(DartType type) {
    if (type is TypeParameterType) return true;
    if (type is InterfaceType) {
      return type.typeArguments.any(_typeContainsTypeParameter);
    }
    if (type is FunctionType) {
      if (_typeContainsTypeParameter(type.returnType)) return true;
      return type.formalParameters.any(
        (p) => _typeContainsTypeParameter(p.type),
      );
    }
    if (type is RecordType) {
      return type.positionalFields.any(
            (f) => _typeContainsTypeParameter(f.type),
          ) ||
          type.namedFields.any((f) => _typeContainsTypeParameter(f.type));
    }
    return false;
  }

  /// The interface element [expression] names as a type (not a value), or null.
  InterfaceElement? _typeReference(Expression expression) {
    final element = switch (expression) {
      SimpleIdentifier() => expression.element,
      PrefixedIdentifier() => expression.identifier.element,
      _ => null,
    };
    return element is InterfaceElement ? element : null;
  }

  bool _wouldCollapse(Expression node, DartType context) => switch (node) {
    InstanceCreationExpression() => _constructorEdit(node, context) != null,
    MethodInvocation() => _staticMethodEdit(node, context) != null,
    PrefixedIdentifier() => _staticMemberEdit(node, context) != null,
    PropertyAccess() => _prefixedStaticMemberEdit(node, context) != null,
    RecordLiteral() =>
      context is RecordType && _anyRecordFieldCollapses(node, context),
    _ => false,
  };
}
