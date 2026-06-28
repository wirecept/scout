import 'dart:convert';

import 'manifest_model.dart';

/// Serializes the capability graph to scout.manifest.json.
///
/// Output is deterministic: maps use sorted keys, lists are stable-sorted.
/// This ensures clean git diffs — the same source always produces the same JSON.
class ManifestSerializer {
  String serialize({
    required String appName,
    required String appVersion,
    required String generatedAt,
    required List<ManifestCapability> capabilities,
    required List<ManifestRoute> routes,
    List<ManifestWorkflow> workflows = const [],
  }) {
    final doc = <String, dynamic>{
      r'$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
      'scout_version': '1.0',
      'generated_at': generatedAt,
      'app': _sortedMap({
        'name': appName,
        'version': appVersion,
        'type': 'flutter_mobile',
      }),
      'capabilities': [
        for (final c in capabilities) _serializeCapability(c),
      ],
      'routes': [
        for (final r in routes) _serializeRoute(r),
      ],
      if (workflows.isNotEmpty)
        'workflows': [
          for (final w in workflows) _serializeWorkflow(w),
        ],
    };

    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(doc);
  }

  Map<String, dynamic> _serializeCapability(ManifestCapability c) {
    final map = <String, dynamic>{
      'id': c.id,
      'label': c.label,
      'category': c.category,
      if (c.description != null) 'description': c.description,
      'discovery_tier': c.discoveryTier.name,
      'confidence': double.parse(c.confidence.toStringAsFixed(2)),
      if (c.sourceFile != null) 'source_file': c.sourceFile,
      'requires_auth': c.requiresAuth,
      if (c.permissions.isNotEmpty) 'permissions': [...c.permissions]..sort(),
      if (c.preconditions.isNotEmpty) 'preconditions': [...c.preconditions],
      'offline_capable': c.offlineCapable,
      if (c.routeId != null) 'route_id': c.routeId,
      if (c.apiIds.isNotEmpty) 'api_ids': [...c.apiIds]..sort(),
      if (c.owner != null) 'owner': c.owner,
      if (c.gdprClass != 'none') 'gdpr': c.gdprClass,
      if (c.analyticsEvent != null) 'analytics_event': c.analyticsEvent,
      if (c.relatedCapabilities.isNotEmpty)
        'related_capabilities': [...c.relatedCapabilities]..sort(),
    };
    return _sortedMap(map);
  }

  Map<String, dynamic> _serializeRoute(ManifestRoute r) {
    final map = <String, dynamic>{
      'id': r.id,
      'path': r.path,
      'access': r.access,
      if (r.name != null) 'name': r.name,
      if (r.pathParams.isNotEmpty) 'path_params': r.pathParams,
      if (r.queryParams.isNotEmpty) 'query_params': r.queryParams,
      if (r.guards.isNotEmpty) 'guards': r.guards,
      if (r.extraTypeName != null) 'extra_type': r.extraTypeName,
    };
    return _sortedMap(map);
  }

  Map<String, dynamic> _serializeWorkflow(ManifestWorkflow w) {
    return _sortedMap({
      'id': w.id,
      'label': w.label,
      if (w.description != null) 'description': w.description,
      'steps': [
        for (final s in w.steps..sort((a, b) => a.order.compareTo(b.order)))
          _sortedMap({
            'order': s.order,
            'capability_id': s.capabilityId,
            if (s.description != null) 'description': s.description,
            if (s.optional) 'optional': true,
          }),
      ],
    });
  }

  /// Returns a new map with keys sorted alphabetically for deterministic output.
  Map<String, dynamic> _sortedMap(Map<String, dynamic> input) {
    final keys = input.keys.toList()..sort();
    return {for (final k in keys) k: input[k]};
  }
}
