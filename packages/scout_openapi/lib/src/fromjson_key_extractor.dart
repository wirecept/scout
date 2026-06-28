import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';

class FromJsonKeyExtractor {
  final Map<String, Map<String, String>> _cache = {};
  final Map<String, Map<String, String>> _toJsonCache = {};

  String _classKey(ClassElement classEl) =>
      '${classEl.library.identifier}#${classEl.name}';

  Future<void> extractFromLibrary(
      LibraryElement library, BuildStep buildStep) async {
    for (final unit in library.units) {
      for (final classEl in unit.classes) {
        final classKey = _classKey(classEl);
        if (_cache.containsKey(classKey)) continue;
        await _extractFromClass(classEl, buildStep);
      }
    }
  }

  Map<String, String> mappingsForClassKey(String classKey) =>
      _cache[classKey] ?? const {};

  /// Returns the toJson key mappings for a class (fieldName → JSON key used when serializing requests).
  Map<String, String> toJsonMappingsForClassKey(String classKey) =>
      _toJsonCache[classKey] ?? const {};

  Future<void> _extractFromClass(
      ClassElement classEl, BuildStep buildStep) async {
    final classKey = _classKey(classEl);

    final fromJsonCtor = classEl.constructors
        .where((c) => c.name == 'fromJson' && c.isFactory)
        .firstOrNull;
    bool hasFromJson = false;

    if (fromJsonCtor != null) {
      AstNode? astNode;
      try {
        astNode =
            await buildStep.resolver.astNodeFor(fromJsonCtor, resolve: true);
      } catch (_) {}

      if (astNode != null) {
        final jsonParamName = fromJsonCtor.parameters.isNotEmpty
            ? fromJsonCtor.parameters.first.name
            : 'json';
        final visitor = _FromJsonVisitor(jsonParamName);
        astNode.accept(visitor);
        _cache[classKey] = visitor.mappings;
        hasFromJson = true;
      }
    }

    if (!hasFromJson) {
      _cache[classKey] = {};
    }

    final toJsonMethod =
        classEl.methods.where((m) => m.name == 'toJson').firstOrNull;
    if (toJsonMethod == null) {
      _toJsonCache[classKey] = {};
      return;
    }

    AstNode? toJsonNode;
    try {
      toJsonNode =
          await buildStep.resolver.astNodeFor(toJsonMethod, resolve: true);
    } catch (_) {}

    if (toJsonNode == null) {
      _toJsonCache[classKey] = {};
      return;
    }

    final toJsonVisitor = _ToJsonVisitor();
    toJsonNode.accept(toJsonVisitor);
    _toJsonCache[classKey] = toJsonVisitor.mappings;

    if (!hasFromJson) {
      _cache[classKey] = toJsonVisitor.mappings;
    }
  }
}

class _FromJsonVisitor extends RecursiveAstVisitor<void> {
  final String _jsonParam;
  final Map<String, String> mappings = {};

  _FromJsonVisitor(this._jsonParam);

  @override
  void visitNamedExpression(NamedExpression node) {
    if (node.parent is! ArgumentList) {
      super.visitNamedExpression(node);
      return;
    }

    final fieldName = node.name.label.name;
    final jsonKey = _findJsonKey(node.expression);
    if (jsonKey != null && jsonKey != fieldName) {
      mappings[fieldName] = jsonKey;
    }
  }

  String? _findJsonKey(Expression expr) => _scanForIndexKey(expr);

  String? _scanForIndexKey(AstNode node) {
    if (node is IndexExpression) {
      final target = node.target;
      final index = node.index;
      if (target is SimpleIdentifier &&
          target.name == _jsonParam &&
          index is StringLiteral) {
        return index.stringValue;
      }
    }
    for (final child in node.childEntities) {
      if (child is AstNode) {
        final result = _scanForIndexKey(child);
        if (result != null) return result;
      }
    }
    return null;
  }
}

class _ToJsonVisitor extends RecursiveAstVisitor<void> {
  final Map<String, String> mappings = {};
  bool _foundTopLevelMap = false;

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    if (_foundTopLevelMap) return;
    _foundTopLevelMap = true;

    for (final element in node.elements) {
      _processCollectionElement(element);
    }
  }

  void _processCollectionElement(CollectionElement element) {
    if (element is MapLiteralEntry) {
      _processMappingEntry(element);
    } else if (element is IfElement) {
      _processCollectionElement(element.thenElement);
      final elseEl = element.elseElement;
      if (elseEl != null) _processCollectionElement(elseEl);
    }
  }

  void _processMappingEntry(MapLiteralEntry entry) {
    final key = entry.key;
    if (key is StringLiteral) {
      final jsonKey = key.stringValue;
      final fieldName = _extractFieldName(entry.value);
      if (jsonKey != null && fieldName != null && jsonKey != fieldName) {
        mappings[fieldName] = jsonKey;
      }
    }
  }

  String? _extractFieldName(Expression expr) {
    if (expr is SimpleIdentifier) return expr.name;
    if (expr is PrefixedIdentifier) return expr.identifier.name;
    if (expr is PropertyAccess && expr.target != null) {
      return _extractFieldName(expr.target!);
    }
    if (expr is PostfixExpression) return _extractFieldName(expr.operand);
    if (expr is AsExpression) return _extractFieldName(expr.expression);
    if (expr is BinaryExpression) return _extractFieldName(expr.leftOperand);
    if (expr is MethodInvocation && expr.target != null) {
      return _extractFieldName(expr.target!);
    }
    return null;
  }
}
