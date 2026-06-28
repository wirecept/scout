import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:scout_router/src/class_scanner.dart';
import 'package:scout_router/src/models/route_info.dart';
import 'package:scout_router/src/route_extractor.dart';
import 'package:scout_router/src/symbol_index.dart';
import 'package:test/test.dart';

/// Flattens a route tree into fullPath strings for easy assertions.
List<String> _paths(List<RouteInfo> routes) {
  final out = <String>[];
  for (final r in routes) {
    out.add(r.fullPath);
    out.addAll(_paths(r.children));
  }
  return out;
}

List<RouteInfo> _extract(String routerSource,
    {List<String> otherFiles = const []}) {
  final index = SymbolIndex();
  for (final src in otherFiles) {
    index.scanSource(src);
  }
  index.scanSource(routerSource);

  final extractor = RouteExtractor(
    classScanner: ClassScanner(),
    privateRoutes: const {},
    routerClassName: 'AppRouter',
    symbolIndex: index,
  );
  return extractor.extract(
      parseString(content: routerSource, throwIfDiagnostics: false).unit);
}

void main() {
  group('cross-file route composition', () {
    test('follows ...spread of route lists defined in other files', () {
      const featureA = '''
        final featureARoutes = [
          GoRoute(path: '/a', builder: (c, s) => null),
          GoRoute(path: '/a/detail', builder: (c, s) => null),
        ];
      ''';
      const featureB = '''
        final featureBRoutes = [
          GoRoute(path: '/b', builder: (c, s) => null),
        ];
      ''';
      const router = '''
        class AppRouter {
          static final routes = [
            ...featureARoutes,
            ...featureBRoutes,
            GoRoute(path: '/home', builder: (c, s) => null),
          ];
        }
      ''';

      final routes = _extract(router, otherFiles: [featureA, featureB]);
      expect(_paths(routes), containsAll(['/a', '/a/detail', '/b', '/home']));
    });

    test('resolves a GoRouter(routes: identifier) referencing another file',
        () {
      const feature = '''
        final appRoutes = [
          GoRoute(path: '/x', builder: (c, s) => null),
        ];
      ''';
      const router = '''
        class AppRouter {
          static final router = GoRouter(routes: appRoutes);
        }
      ''';

      final routes = _extract(router, otherFiles: [feature]);
      expect(_paths(routes), contains('/x'));
    });

    test('resolves a bare-identifier child routes: list across files', () {
      const feature = '''
        final childRoutes = [
          GoRoute(path: 'settings', builder: (c, s) => null),
        ];
      ''';
      const router = '''
        class AppRouter {
          static final routes = [
            GoRoute(path: '/account', builder: (c, s) => null, routes: childRoutes),
          ];
        }
      ''';

      final routes = _extract(router, otherFiles: [feature]);
      expect(_paths(routes), containsAll(['/account', '/account/settings']));
    });

    test('terminates on a spread cycle without infinite recursion', () {
      const a =
          'final aRoutes = [GoRoute(path: "/a", builder: (c, s) => null), ...bRoutes];';
      const b =
          'final bRoutes = [GoRoute(path: "/b", builder: (c, s) => null), ...aRoutes];';
      const router = '''
        class AppRouter {
          static final routes = [...aRoutes];
        }
      ''';

      final routes = _extract(router, otherFiles: [a, b]);
      // Both routes discovered exactly once; the A→B→A cycle is broken.
      expect(_paths(routes)..sort(), ['/a', '/b']);
    });

    test('deduplicates routes reachable through multiple entry points', () {
      const feature =
          'final shared = [GoRoute(path: "/shared", builder: (c, s) => null)];';
      const router = '''
        class AppRouter {
          static final routes = [...shared];
          static final altRoutes = [...shared];
        }
      ''';

      final routes = _extract(router, otherFiles: [feature]);
      expect(_paths(routes).where((p) => p == '/shared').length, 1);
    });
  });
}
