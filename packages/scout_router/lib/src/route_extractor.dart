import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'class_scanner.dart';
import 'models/route_info.dart';
import 'symbol_index.dart';

/// Configures how access levels are inferred from the route tree.
class AccessLevelConfig {
  /// Maps a static `List<String>` field name in the router class to an
  /// access-level label. Checked in iteration order; first match wins.
  final List<MapEntry<String, String>> listRules;

  /// Maps a path prefix to an access-level label. Checked after list rules,
  /// in iteration order; first prefix match wins.
  final List<MapEntry<String, String>> pathPrefixRules;

  /// Fallback label when no rule matches.
  final String defaultAccess;

  const AccessLevelConfig({
    this.listRules = const [],
    this.pathPrefixRules = const [],
    this.defaultAccess = 'authenticated',
  });
}

class RouteExtractor {
  final ClassScanner classScanner;
  final Set<String> privateRoutes;
  final String routerClassName;
  final AccessLevelConfig accessConfig;

  /// Package-wide index of named lists/strings, enabling cross-file route
  /// composition (`...featureARoutes`). Null falls back to single-file behavior.
  final SymbolIndex? symbolIndex;

  RouteExtractor({
    required this.classScanner,
    required this.privateRoutes,
    this.routerClassName = 'AppRouter',
    this.accessConfig = const AccessLevelConfig(),
    this.symbolIndex,
  });

  final Map<String, String> _consts = {};
  final Map<String, List<String>> _lists = {};

  /// Route-list names currently being expanded, to break `A → B → A` cycles.
  final Set<String> _expandingLists = {};

  List<RouteInfo> extract(CompilationUnit unit) {
    _collectStaticConsts(unit);
    _collectStaticLists(unit);
    return _extractRoutes(unit);
  }

  void _collectStaticConsts(CompilationUnit unit) {
    _visitRouterFields(unit, (varDecl, isStatic, isConst) {
      if (!isStatic || !isConst) return;
      final value = _resolveString(varDecl.initializer);
      if (value != null) _consts[varDecl.name.lexeme] = value;
    });
  }

  void _collectStaticLists(CompilationUnit unit) {
    _visitRouterFields(unit, (varDecl, isStatic, isConst) {
      if (!isStatic || !isConst) return;
      if (varDecl.initializer is! ListLiteral) return;
      _lists[varDecl.name.lexeme] =
          _resolveStringList(varDecl.initializer as ListLiteral);
    });
  }

  List<RouteInfo> _extractRoutes(CompilationUnit unit) {
    final all = <RouteInfo>[];
    final seen = <String>{};

    void collect(List<RouteInfo> routes) {
      for (final r in routes) {
        if (seen.add(r.fullPath)) all.add(r);
      }
    }

    void processInit(Expression init) {
      if (init is ListLiteral && _looksLikeRouteList(init)) {
        collect(_fromList(init, parent: ''));
      } else {
        final list = _routesFromGoRouter(init);
        if (list != null) collect(_fromList(list, parent: ''));
      }
    }

    // 1. All fields in the router class — static, instance, const, final.
    for (final decl in unit.declarations) {
      if (decl is! ClassDeclaration || decl.name.lexeme != routerClassName) {
        continue;
      }
      for (final member in decl.members) {
        if (member is FieldDeclaration) {
          for (final v in member.fields.variables) {
            if (v.initializer != null) processInit(v.initializer!);
          }
        }
        // Getters and methods that return / create a GoRouter.
        if (member is MethodDeclaration) {
          member.body.accept(
            _GoRouterBodyVisitor((list) => collect(_fromList(list, parent: '')),
                _resolveRouteList),
          );
        }
      }
    }

    // 2. Top-level variables (router defined outside any class).
    for (final decl in unit.declarations) {
      if (decl is! TopLevelVariableDeclaration) continue;
      for (final v in decl.variables.variables) {
        if (v.initializer != null) processInit(v.initializer!);
      }
    }

    // 3. Top-level functions / getters that return a GoRouter.
    for (final decl in unit.declarations) {
      if (decl is FunctionDeclaration) {
        decl.functionExpression.body.accept(
          _GoRouterBodyVisitor((list) => collect(_fromList(list, parent: '')),
              _resolveRouteList),
        );
      }
    }

    return all;
  }

  /// Returns true if [list] looks like a route list: it contains a
  /// GoRoute/ShellRoute/StatefulShellRoute element, or a `...spread` that
  /// resolves (via the cross-file index) to another route list.
  bool _looksLikeRouteList(ListLiteral list) {
    for (final el in list.elements) {
      final name = _constructorName(el);
      if (name == 'GoRoute' ||
          name == 'ShellRoute' ||
          name == 'StatefulShellRoute') {
        return true;
      }
      if (el is SpreadElement && _resolveRouteList(el.expression) != null) {
        return true;
      }
    }
    return false;
  }

  /// Returns the `routes:` list from a `GoRouter(...)` constructor expression,
  /// resolving a bare-identifier `routes:` argument through the cross-file index.
  ListLiteral? _routesFromGoRouter(Expression expr) {
    ArgumentList? args;
    if (expr is InstanceCreationExpression &&
        expr.constructorName.type.name2.lexeme == 'GoRouter') {
      args = expr.argumentList;
    } else if (expr is MethodInvocation && expr.methodName.name == 'GoRouter') {
      args = expr.argumentList;
    }
    if (args == null) return null;
    for (final arg in args.arguments.whereType<NamedExpression>()) {
      if (arg.name.label.name == 'routes') {
        return _resolveRouteList(arg.expression);
      }
    }
    return null;
  }

  List<RouteInfo> _fromList(ListLiteral list, {required String parent}) {
    final result = <RouteInfo>[];
    for (final el in list.elements) {
      final extracted = _extractFromElement(el, parent: parent);
      result.addAll(extracted);
    }
    return result;
  }

  /// Handles `GoRoute(...)`, `ShellRoute(...)`, and `StatefulShellRoute(...)`.
  /// Shell routes are transparent wrappers — their children are promoted to the
  /// parent path level rather than appearing as a nested route node.
  List<RouteInfo> _extractFromElement(CollectionElement el,
      {required String parent}) {
    // `...featureARoutes` — follow the spread to its list, possibly in another file.
    if (el is SpreadElement) {
      final name = _identifierName(el.expression);
      final list = _resolveRouteList(el.expression);
      if (list == null) return const [];
      if (name != null && !_expandingLists.add(name)) {
        return const []; // cycle guard
      }
      final result = _fromList(list, parent: parent);
      if (name != null) _expandingLists.remove(name);
      return result;
    }

    final goRouteArgs = _goRouteArgs(el);
    if (goRouteArgs != null) {
      final info = _fromArgs(goRouteArgs, parent: parent);
      return info == null ? const [] : [info];
    }

    final shellChildren = _shellRouteChildren(el);
    if (shellChildren != null) {
      return _fromList(shellChildren, parent: parent);
    }

    return const [];
  }

  /// Resolves an expression to a route ListLiteral: an inline list, or a
  /// bare/prefixed/property identifier looked up in the cross-file [symbolIndex].
  ListLiteral? _resolveRouteList(Expression expr) {
    if (expr is ListLiteral) return expr;
    final name = _identifierName(expr);
    if (name == null) return null;
    return symbolIndex?.lists[name];
  }

  String? _identifierName(Expression expr) {
    if (expr is SimpleIdentifier) return expr.name;
    if (expr is PrefixedIdentifier) return expr.identifier.name;
    if (expr is PropertyAccess) return expr.propertyName.name;
    return null;
  }

  ArgumentList? _goRouteArgs(CollectionElement el) {
    if (el is MethodInvocation && el.methodName.name == 'GoRoute') {
      return el.argumentList;
    }
    if (el is InstanceCreationExpression &&
        el.constructorName.type.name2.lexeme == 'GoRoute') {
      return el.argumentList;
    }
    return null;
  }

  /// Returns the `routes:` list from a `ShellRoute` or `StatefulShellRoute`,
  /// so the extractor can recurse into its children without adding a wrapper node.
  ListLiteral? _shellRouteChildren(CollectionElement el) {
    final name = _constructorName(el);
    if (name != 'ShellRoute' && name != 'StatefulShellRoute') return null;
    final args = _argumentList(el);
    if (args == null) return null;
    for (final arg in args.arguments.whereType<NamedExpression>()) {
      if (arg.name.label.name == 'branches' ||
          arg.name.label.name == 'routes') {
        if (arg.expression is ListLiteral) return arg.expression as ListLiteral;
      }
    }
    return null;
  }

  String? _constructorName(CollectionElement el) {
    if (el is MethodInvocation) return el.methodName.name;
    if (el is InstanceCreationExpression) {
      return el.constructorName.type.name2.lexeme;
    }
    return null;
  }

  ArgumentList? _argumentList(CollectionElement el) {
    if (el is MethodInvocation) return el.argumentList;
    if (el is InstanceCreationExpression) return el.argumentList;
    return null;
  }

  RouteInfo? _fromArgs(ArgumentList argList, {required String parent}) {
    String? path;
    String? name;
    FunctionBody? builderBody;
    ListLiteral? childList;
    Expression? redirectExpr;

    for (final arg in argList.arguments.whereType<NamedExpression>()) {
      switch (arg.name.label.name) {
        case 'path':
          path = _resolveString(arg.expression);
        case 'name':
          name = _resolveString(arg.expression) ?? _identName(arg.expression);
        case 'builder':
        case 'pageBuilder':
          if (arg.expression is FunctionExpression) {
            builderBody = (arg.expression as FunctionExpression).body;
          }
        case 'redirect':
          redirectExpr = arg.expression;
        case 'routes':
          childList = _resolveRouteList(arg.expression);
      }
    }

    if (path == null) return null;

    final fullPath = _joinPaths(parent, path);

    if (privateRoutes.contains(fullPath) || privateRoutes.contains(path)) {
      return null;
    }

    final extraTypeName = builderBody != null ? _extraType(builderBody) : null;
    final guards =
        redirectExpr != null ? _extractGuards(redirectExpr) : const <String>[];

    return RouteInfo(
      fullPath: fullPath,
      name: name,
      access: _accessFor(fullPath: fullPath, path: path),
      pathParams: _pathParams(path),
      queryParams: builderBody != null ? _queryParams(builderBody) : const [],
      extraTypeName: extraTypeName,
      extraFields: extraTypeName != null
          ? classScanner.fieldsFor(extraTypeName)
          : const [],
      guards: guards,
      children:
          childList != null ? _fromList(childList, parent: fullPath) : const [],
    );
  }

  List<String> _extractGuards(Expression expr) {
    if (expr is FunctionExpression) return const ['<inline>'];
    if (expr is SimpleIdentifier) return [expr.name];
    if (expr is PrefixedIdentifier) {
      return ['${expr.prefix.name}.${expr.identifier.name}'];
    }
    if (expr is PropertyAccess && expr.target is SimpleIdentifier) {
      return [
        '${(expr.target as SimpleIdentifier).name}.${expr.propertyName.name}'
      ];
    }
    return const [];
  }

  void _visitRouterFields(
    CompilationUnit unit,
    void Function(VariableDeclaration, bool isStatic, bool isConst) fn,
  ) {
    for (final decl in unit.declarations) {
      if (decl is! ClassDeclaration || decl.name.lexeme != routerClassName) {
        continue;
      }
      for (final member in decl.members) {
        if (member is! FieldDeclaration) continue;
        final isStatic = member.isStatic;
        final isConst = member.fields.isConst;
        for (final v in member.fields.variables) {
          fn(v, isStatic, isConst);
        }
      }
    }
  }

  String? _resolveString(Expression? expr) {
    if (expr == null) return null;
    if (expr is SimpleStringLiteral) return expr.value;
    if (expr is AdjacentStrings) {
      final buf = StringBuffer();
      for (final s in expr.strings) {
        final p = _resolveString(s);
        if (p == null) return null;
        buf.write(p);
      }
      return buf.toString();
    }
    if (expr is StringInterpolation) {
      final buf = StringBuffer();
      for (final el in expr.elements) {
        if (el is InterpolationString) {
          buf.write(el.value);
        } else if (el is InterpolationExpression) {
          final p = _resolveString(el.expression);
          if (p == null) return null;
          buf.write(p);
        }
      }
      return buf.toString();
    }
    if (expr is SimpleIdentifier) {
      return _consts[expr.name] ?? symbolIndex?.strings[expr.name];
    }
    if (expr is PrefixedIdentifier) {
      return _consts[expr.identifier.name] ??
          symbolIndex?.strings[expr.identifier.name];
    }
    return null;
  }

  List<String> _resolveStringList(ListLiteral list) {
    final result = <String>[];
    for (final el in list.elements) {
      if (el is SpreadElement) {
        final name = _identifierName(el.expression);
        if (name == null) continue;
        if (_lists.containsKey(name)) {
          result.addAll(_lists[name]!);
        } else if (symbolIndex?.lists[name] != null &&
            _expandingLists.add(name)) {
          // Cross-file string list, with a cycle guard.
          result.addAll(_resolveStringList(symbolIndex!.lists[name]!));
          _expandingLists.remove(name);
        }
      } else if (el is Expression) {
        final v = _resolveString(el);
        if (v != null) result.add(v);
      }
    }
    return result;
  }

  String? _identName(Expression expr) =>
      expr is SimpleIdentifier ? expr.name : null;

  String _joinPaths(String parent, String child) {
    if (child.startsWith('/')) return child;
    if (parent.isEmpty) return '/$child';
    return '${parent.endsWith('/') ? parent.substring(0, parent.length - 1) : parent}/$child';
  }

  static final _pathParamRe = RegExp(r':([a-zA-Z_]\w*)');

  List<String> _pathParams(String path) =>
      _pathParamRe.allMatches(path).map((m) => m.group(1)!).toList();

  String? _extraType(FunctionBody body) {
    final v = _ExtraTypeVisitor();
    body.accept(v);
    return v.result;
  }

  List<String> _queryParams(FunctionBody body) {
    final v = _QueryParamVisitor();
    body.accept(v);
    return v.keys;
  }

  String _accessFor({required String fullPath, required String path}) {
    // 1. Check list-based rules first (exact membership).
    for (final entry in accessConfig.listRules) {
      final list = _lists[entry.key] ?? [];
      if (list.contains(fullPath) || list.contains(path)) return entry.value;
    }

    // 2. Check path-prefix rules.
    for (final entry in accessConfig.pathPrefixRules) {
      if (fullPath.startsWith(entry.key)) return entry.value;
    }

    // 3. Fall back to the configured default.
    return accessConfig.defaultAccess;
  }
}

/// Walks a function/method body and fires [onRouteList] for every
/// `GoRouter(routes: [...])` constructor call found inside it.
class _GoRouterBodyVisitor extends RecursiveAstVisitor<void> {
  final void Function(ListLiteral) onRouteList;
  final ListLiteral? Function(Expression) resolveRouteList;
  _GoRouterBodyVisitor(this.onRouteList, this.resolveRouteList);

  void _check(String name, ArgumentList args) {
    if (name != 'GoRouter') return;
    for (final arg in args.arguments.whereType<NamedExpression>()) {
      if (arg.name.label.name == 'routes') {
        final list = resolveRouteList(arg.expression);
        if (list != null) onRouteList(list);
        return;
      }
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _check(node.constructorName.type.name2.lexeme, node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _check(node.methodName.name, node.argumentList);
    super.visitMethodInvocation(node);
  }
}

class _ExtraTypeVisitor extends RecursiveAstVisitor<void> {
  String? result;

  @override
  void visitAsExpression(AsExpression node) {
    if (result != null) return;
    if (_isStateExtra(node.expression)) {
      result = node.type.toSource().replaceAll('?', '').trim();
    }
    super.visitAsExpression(node);
  }

  bool _isStateExtra(Expression e) =>
      (e is PrefixedIdentifier &&
          e.prefix.name == 'state' &&
          e.identifier.name == 'extra') ||
      (e is PropertyAccess &&
          e.propertyName.name == 'extra' &&
          e.target is SimpleIdentifier &&
          (e.target as SimpleIdentifier).name == 'state');
}

class _QueryParamVisitor extends RecursiveAstVisitor<void> {
  final List<String> keys = [];
  final Set<String> _seen = {};

  @override
  void visitIndexExpression(IndexExpression node) {
    final t = node.target;
    final isQP = (t is PrefixedIdentifier &&
            t.prefix.name == 'state' &&
            t.identifier.name == 'queryParameters') ||
        (t is PropertyAccess &&
            t.propertyName.name == 'queryParameters' &&
            t.target is SimpleIdentifier &&
            (t.target as SimpleIdentifier).name == 'state');

    if (isQP && node.index is StringLiteral) {
      final key = (node.index as StringLiteral).stringValue;
      if (key != null && _seen.add(key)) keys.add(key);
    }
    super.visitIndexExpression(node);
  }
}
