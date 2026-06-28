import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:glob/glob.dart';
import 'package:scout_annotations/scout_annotations.dart';
import 'package:source_gen/source_gen.dart';

// scout_router internals
import 'package:scout_router/src/class_scanner.dart';
import 'package:scout_router/src/models/route_info.dart';
import 'package:scout_router/src/route_extractor.dart'
    show AccessLevelConfig, RouteExtractor;

import 'capability_assembler.dart';
import 'capability_inferrer.dart';
import 'manifest_model.dart';
import 'manifest_serializer.dart';

Builder scoutBuilder(BuilderOptions options) => ScoutBuilder(options.config);

const _capabilityChecker = TypeChecker.fromRuntime(Capability);
const _workflowChecker = TypeChecker.fromRuntime(Workflow);

class ScoutBuilder implements Builder {
  final Map<String, dynamic> _options;

  ScoutBuilder(this._options);

  @override
  Map<String, List<String>> get buildExtensions => {
        r'$package$': ['scout.manifest.json'],
      };

  String get _routerFile =>
      _options['router_file'] as String? ?? 'lib/router.dart';
  String get _routerClass => _options['router_class'] as String? ?? 'AppRouter';
  String get _modelScanPath =>
      _options['model_scan_path'] as String? ?? 'lib/**/*.dart';
  String get _scanPath => _options['scan_path'] as String? ?? 'lib/**/*.dart';
  String get _appName => _options['app_name'] as String? ?? 'Flutter App';
  String get _appVersion => _options['app_version'] as String? ?? '0.0.1';

  @override
  Future<void> build(BuildStep buildStep) async {
    // --- Pass 1: Route analysis ---
    final routes = await _extractRoutes(buildStep);

    // --- Pass 2: @Capability and @Workflow annotation scan ---
    final (annotatedCapabilities, workflows) =
        await _extractAnnotations(buildStep);

    // --- Tier 1: Infer capabilities from routes ---
    final inferrer = CapabilityInferrer();
    final inferredCapabilities =
        routes.map(inferrer.infer).whereType<ManifestCapability>().toList();

    // --- Assembly: Tier 2 > Tier 1 ---
    final assembler = CapabilityAssembler();
    final capabilities = assembler.assemble(
      inferred: inferredCapabilities,
      annotated: annotatedCapabilities,
    );

    if (capabilities.isEmpty) {
      log.warning(
          '[scout_builder] No capabilities found. Skipping manifest generation.');
      return;
    }

    final now = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceFirst(RegExp(r'\.\d+Z$'), 'Z');
    final manifest = ManifestSerializer().serialize(
      appName: _appName,
      appVersion: _appVersion,
      generatedAt: now,
      capabilities: capabilities,
      routes: routes,
      workflows: workflows,
    );

    await buildStep.writeAsString(
      AssetId(buildStep.inputId.package, 'scout.manifest.json'),
      manifest,
    );

    final annotatedCount = annotatedCapabilities.length;
    final inferredCount = capabilities.length - annotatedCount;
    log.info(
      '[scout_builder] Generated scout.manifest.json — '
      '${capabilities.length} capabilities ($annotatedCount annotated, $inferredCount inferred), '
      '${routes.length} routes.',
    );
  }

  Future<List<ManifestRoute>> _extractRoutes(BuildStep buildStep) async {
    final routerAsset = AssetId(buildStep.inputId.package, _routerFile);
    if (!await buildStep.canRead(routerAsset)) {
      log.warning(
          '[scout_builder] Router file "$_routerFile" not found. Route pass skipped.');
      return [];
    }

    final classScanner = ClassScanner();
    await for (final id in buildStep.findAssets(Glob(_modelScanPath))) {
      if (!id.path.endsWith('.dart')) continue;
      if (id.path.contains('.g.dart') || id.path.contains('.freezed.dart'))
        continue;
      try {
        classScanner.scanSource(await buildStep.readAsString(id));
      } catch (_) {}
    }

    final source = await buildStep.readAsString(routerAsset);
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    final extractor = RouteExtractor(
      classScanner: classScanner,
      privateRoutes: const {},
      routerClassName: _routerClass,
      accessConfig: _defaultAccessConfig(),
    );

    final routeInfos = extractor.extract(unit);
    final flat = <RouteInfo>[];
    _flattenRoutes(routeInfos, flat);

    return flat.map(_toManifestRoute).toList();
  }

  Future<(List<ManifestCapability>, List<ManifestWorkflow>)>
      _extractAnnotations(
    BuildStep buildStep,
  ) async {
    final capabilities = <ManifestCapability>[];
    final workflows = <ManifestWorkflow>[];

    await for (final inputId in buildStep.findAssets(Glob(_scanPath))) {
      if (!inputId.path.endsWith('.dart')) continue;
      if (inputId.path.contains('.g.dart') ||
          inputId.path.contains('.freezed.dart')) continue;

      LibraryElement library;
      try {
        if (!await buildStep.resolver.isLibrary(inputId)) continue;
        library = await buildStep.resolver.libraryFor(inputId);
      } catch (_) {
        continue;
      }

      for (final unit in library.units) {
        for (final classEl in unit.classes) {
          final capAnn = _capabilityChecker.firstAnnotationOf(classEl);
          if (capAnn != null) {
            capabilities.add(_readCapability(capAnn, classEl, inputId.path));
          }

          final wfAnn = _workflowChecker.firstAnnotationOf(classEl);
          if (wfAnn != null) {
            workflows.add(_readWorkflow(wfAnn));
          }
        }
      }
    }

    return (capabilities, workflows);
  }

  ManifestCapability _readCapability(
    dynamic ann,
    ClassElement classEl,
    String filePath,
  ) {
    String _str(String field) => ann.getField(field)?.toStringValue() ?? '';
    List<String> _list(String field) =>
        ann
            .getField(field)
            ?.toListValue()
            ?.map((e) => e.toStringValue() ?? '')
            .toList() ??
        [];

    final gdprField = ann.getField('gdpr')?.variable?.name ?? 'none';

    return ManifestCapability(
      id: _str('id'),
      label: _str('label'),
      category: _str('category'),
      description: ann.getField('description')?.toStringValue(),
      discoveryTier: DiscoveryTier.annotated,
      confidence: 1.0,
      sourceFile: filePath,
      requiresAuth:
          _list('permissions').isNotEmpty || _list('preconditions').isNotEmpty,
      permissions: _list('permissions'),
      preconditions: _list('preconditions'),
      offlineCapable: ann.getField('offlineCapable')?.toBoolValue() ?? false,
      owner: ann.getField('owner')?.toStringValue(),
      gdprClass: gdprField,
      analyticsEvent: ann.getField('analyticsEvent')?.toStringValue(),
      relatedCapabilities: _list('relatedCapabilities'),
    );
  }

  ManifestWorkflow _readWorkflow(dynamic ann) {
    final id = ann.getField('id')?.toStringValue() ?? '';
    final label = ann.getField('label')?.toStringValue() ?? '';
    final description = ann.getField('description')?.toStringValue();
    final stepsRaw = ann.getField('steps')?.toListValue() ?? [];

    final steps = stepsRaw.map((s) {
      return ManifestWorkflowStep(
        order: s.getField('order')?.toIntValue() ?? 0,
        capabilityId: s.getField('capabilityId')?.toStringValue() ?? '',
        description: s.getField('description')?.toStringValue(),
        optional: s.getField('optional')?.toBoolValue() ?? false,
      );
    }).toList();

    return ManifestWorkflow(
        id: id, label: label, description: description, steps: steps);
  }

  ManifestRoute _toManifestRoute(RouteInfo r) {
    final id = r.name ?? _pathToId(r.fullPath);
    return ManifestRoute(
      id: id,
      path: r.fullPath,
      name: r.name,
      access: r.access,
      pathParams: r.pathParams,
      queryParams: r.queryParams,
      guards: r.guards,
      extraTypeName: r.extraTypeName,
    );
  }

  String _pathToId(String path) {
    return path
        .replaceAll(RegExp(r'[/:{}]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  void _flattenRoutes(List<RouteInfo> routes, List<RouteInfo> out) {
    for (final r in routes) {
      out.add(r);
      _flattenRoutes(r.children, out);
    }
  }

  AccessLevelConfig _defaultAccessConfig() {
    final rawLevels = _options['access_levels'] as Map? ?? const {};
    final rawPrefixes = _options['path_prefix_rules'] as Map? ?? const {};
    return AccessLevelConfig(
      listRules: rawLevels.entries
          .map((e) => MapEntry(e.key as String, e.value as String))
          .toList(),
      pathPrefixRules: rawPrefixes.entries
          .map((e) => MapEntry(e.key as String, e.value as String))
          .toList(),
      defaultAccess: _options['default_access'] as String? ?? 'authenticated',
    );
  }
}
