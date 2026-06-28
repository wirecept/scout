import 'dart:io';

import '../manifest_reader.dart';

/// Validates the manifest for completeness and internal consistency.
/// Returns exit code: 0 = pass, 1 = failures present.
int runValidate(ManifestReader reader) {
  final caps = reader.capabilities;
  final routes = reader.routes;

  var failures = 0;
  var warnings = 0;

  // Check: all capability IDs are valid snake_case.
  final idPattern = RegExp(r'^[a-z][a-z0-9_]*$');
  for (final c in caps) {
    final id = c['id'] as String? ?? '';
    if (!idPattern.hasMatch(id)) {
      _fail('Capability "$id" has an invalid ID format (must be snake_case).');
      failures++;
    }
  }

  if (failures == 0) {
    _pass('${caps.length} capabilities have valid IDs.');
  }

  // Check: all route IDs referenced by capabilities exist.
  final routeIds = routes.map((r) => r['id'] as String).toSet();
  for (final c in caps) {
    final routeId = c['route_id'] as String?;
    if (routeId != null && !routeIds.contains(routeId)) {
      _fail('Capability "${c['id']}" references unknown route_id "$routeId".');
      failures++;
    }
  }

  // Check: routes with auth have at least one linked capability.
  final capsByRouteId = <String, List<Map<String, dynamic>>>{};
  for (final c in caps) {
    final routeId = c['route_id'] as String?;
    if (routeId != null) capsByRouteId.putIfAbsent(routeId, () => []).add(c);
  }

  final orphanRoutes = routes
      .where((r) => (r['access'] as String? ?? '') != 'public')
      .where((r) => !capsByRouteId.containsKey(r['id']))
      .toList();

  if (orphanRoutes.isNotEmpty) {
    _fail(
        '${orphanRoutes.length} authenticated route(s) have no linked capability:');
    for (final r in orphanRoutes) {
      stderr.writeln('          ${r['path']} [${r['access']}]');
    }
    failures++;
  }

  // Warning: capabilities missing description.
  final noDesc = caps.where((c) => c['description'] == null).toList();
  if (noDesc.isNotEmpty) {
    _warn('${noDesc.length} capability(s) missing description field.');
    warnings++;
  }

  // Warning: inferred capabilities with confidence < 0.6.
  final lowConf = caps
      .where((c) =>
          c['discovery_tier'] == 'inferred' &&
          (c['confidence'] as num? ?? 1.0) < 0.6)
      .toList();
  if (lowConf.isNotEmpty) {
    _warn('${lowConf.length} inferred capability(s) have confidence < 0.6:');
    for (final c in lowConf) {
      stderr.writeln('    ? ${c['id']} [${c['confidence']}]');
    }
    warnings++;
  }

  stdout.writeln();
  if (failures == 0) {
    stdout.writeln('  Result: PASS ($warnings warning(s))');
    return 0;
  } else {
    stdout
        .writeln('  Result: FAIL ($failures failure(s), $warnings warning(s))');
    return 1;
  }
}

void _pass(String msg) => stdout.writeln('  \x1B[32mPASS\x1B[0m  $msg');
void _fail(String msg) => stdout.writeln('  \x1B[31mFAIL\x1B[0m  $msg');
void _warn(String msg) => stdout.writeln('  \x1B[33mWARN\x1B[0m  $msg');
