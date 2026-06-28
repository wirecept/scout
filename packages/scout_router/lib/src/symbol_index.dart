import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// A package-wide index of named list and string symbols, built by parsing
/// every Dart file in the scan path.
///
/// This is what lifts `scout_router`'s single-file constraint: real apps split
/// their router by feature module —
/// ```dart
/// // app_router.dart
/// final routes = [...featureARoutes, ...featureBRoutes];
/// // feature_a/routes.dart
/// final featureARoutes = [GoRoute(path: '/a', ...)];
/// ```
/// The extractor follows those `...spread` references and bare-identifier route
/// lists by name through this index, across file boundaries.
///
/// Resolution is name-based (parse-only, no import-graph resolution), matching
/// the extractor's existing syntactic `GoRoute`/`ShellRoute` matching. Two
/// top-level symbols with the same name in different libraries would collide;
/// in practice route-list names are unique. Full import-aware resolution via
/// the resolved analyzer remains a future option.
class SymbolIndex {
  /// name → list literal initializer (top-level or static field).
  final Map<String, ListLiteral> lists = {};

  /// name → string value, for path/name constants referenced across files.
  final Map<String, String> strings = {};

  void scanSource(String source) {
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    for (final decl in unit.declarations) {
      if (decl is TopLevelVariableDeclaration) {
        _addVars(decl.variables);
      } else if (decl is ClassDeclaration) {
        for (final member in decl.members) {
          if (member is FieldDeclaration && member.isStatic) {
            _addVars(member.fields);
          }
        }
      }
    }
  }

  void _addVars(VariableDeclarationList vars) {
    for (final v in vars.variables) {
      final name = v.name.lexeme;
      final init = v.initializer;
      // First definition wins — deterministic across an unordered file scan.
      if (init is ListLiteral) {
        lists.putIfAbsent(name, () => init);
      } else if (init is SimpleStringLiteral) {
        strings.putIfAbsent(name, () => init.value);
      }
    }
  }
}
