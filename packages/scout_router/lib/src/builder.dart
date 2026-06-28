import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:build/build.dart';
import 'package:glob/glob.dart';

import 'class_scanner.dart';
import 'json_serializer.dart';
import 'markdown_serializer.dart';
import 'models/route_info.dart';
import 'route_extractor.dart';
import 'symbol_index.dart';
import 'yaml_serializer.dart';

Builder routeInspectorBuilder(BuilderOptions options) =>
    RouteInspectorBuilder(options.config);

class RouteInspectorBuilder implements Builder {
  final Map<String, dynamic> _options;

  RouteInspectorBuilder(this._options);

  @override
  Map<String, List<String>> get buildExtensions {
    final path = _outputPath;
    return {
      r'$package$': [path]
    };
  }

  String get _outputPath {
    if (_options.containsKey('output_path')) {
      return _options['output_path'] as String;
    }
    return switch (_outputFormat) {
      'json' => 'route_map.json',
      'markdown' => 'route_map.md',
      _ => 'route_map.yaml',
    };
  }

  String get _outputFormat =>
      (_options['output_format'] as String? ?? 'yaml').toLowerCase();

  @override
  Future<void> build(BuildStep buildStep) async {
    final routerFile = _options['router_file'] as String? ?? 'lib/router.dart';
    final routerClass = _options['router_class'] as String? ?? 'AppRouter';
    final modelPath = _options['model_scan_path'] as String? ?? 'lib/**/*.dart';
    final privateRoutes =
        (_options['private_routes'] as List?)?.cast<String>().toSet() ??
            <String>{};

    final accessConfig = _parseAccessConfig();

    final classScanner = ClassScanner();
    final symbolIndex = SymbolIndex();
    await for (final id in buildStep.findAssets(Glob(modelPath))) {
      if (!id.path.endsWith('.dart')) continue;
      if (id.path.contains('.g.dart') || id.path.contains('.freezed.dart')) {
        continue;
      }
      try {
        final src = await buildStep.readAsString(id);
        classScanner.scanSource(src);
        // Index named route lists / string consts across every scanned file so
        // the extractor can follow cross-file `...featureRoutes` composition.
        symbolIndex.scanSource(src);
      } catch (e) {
        log.fine('[scout_router] Skipped ${id.path} during model scan: $e');
      }
    }

    final routerAsset = AssetId(buildStep.inputId.package, routerFile);
    if (!await buildStep.canRead(routerAsset)) {
      log.warning(
          '[scout_router] Router file not found at "$routerFile". Skipping.');
      return;
    }

    final source = await buildStep.readAsString(routerAsset);
    // Ensure the router file's own named lists are indexed even if it falls
    // outside model_scan_path. putIfAbsent keeps this idempotent.
    symbolIndex.scanSource(source);
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;

    final extractor = RouteExtractor(
      classScanner: classScanner,
      privateRoutes: privateRoutes,
      routerClassName: routerClass,
      accessConfig: accessConfig,
      symbolIndex: symbolIndex,
    );
    final routes = extractor.extract(unit);

    if (routes.isEmpty) {
      log.warning(
          '[scout_router] No GoRoute definitions found in "$routerFile". Skipping.');
      return;
    }

    final output = _serialize(routes);
    await buildStep.writeAsString(
      AssetId(buildStep.inputId.package, _outputPath),
      output,
    );

    log.info(
        '[scout_router] Generated $_outputPath — ${_count(routes)} route(s).');
  }

  String _serialize(List<RouteInfo> routes) => switch (_outputFormat) {
        'json' => RouteMapJsonSerializer().serialize(routes),
        'markdown' => RouteMapMarkdownSerializer().serialize(routes),
        _ => RouteMapYamlSerializer().serialize(routes),
      };

  AccessLevelConfig _parseAccessConfig() {
    final rawLevels = _options['access_levels'] as Map? ?? const {};
    final listRules = rawLevels.entries
        .map((e) => MapEntry(e.key as String, e.value as String))
        .toList();

    final rawPrefixes = _options['path_prefix_rules'] as Map? ?? const {};
    final pathPrefixRules = rawPrefixes.entries
        .map((e) => MapEntry(e.key as String, e.value as String))
        .toList();

    final defaultAccess =
        _options['default_access'] as String? ?? 'authenticated';

    return AccessLevelConfig(
      listRules: listRules,
      pathPrefixRules: pathPrefixRules,
      defaultAccess: defaultAccess,
    );
  }

  int _count(List<RouteInfo> routes) =>
      routes.fold(0, (s, r) => s + 1 + _count(r.children));
}
