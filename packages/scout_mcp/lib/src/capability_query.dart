import 'package:scout_cli/scout_cli.dart';

/// Query and filter operations over the capability manifest.
class CapabilityQuery {
  final ManifestReader _reader;

  CapabilityQuery(this._reader);

  /// All capabilities, optionally filtered.
  List<Map<String, dynamic>> listCapabilities({
    String? role,
    String? category,
    String? access,
    String? search,
  }) {
    var caps = _reader.capabilities;

    if (role != null && role.isNotEmpty) {
      caps = caps.where((c) {
        final perms = (c['permissions'] as List? ?? []).cast<String>();
        return perms.any((p) => p.toLowerCase().contains(role.toLowerCase()));
      }).toList();
    }

    if (category != null && category.isNotEmpty) {
      caps = caps.where((c) => c['category'] == category).toList();
    }

    if (access != null) {
      final wantsAuth = access != 'public';
      caps = caps
          .where((c) => (c['requires_auth'] as bool? ?? true) == wantsAuth)
          .toList();
    }

    if (search != null && search.isNotEmpty) {
      final q = search.toLowerCase();
      caps = caps.where((c) {
        final id = (c['id'] as String? ?? '').toLowerCase();
        final label = (c['label'] as String? ?? '').toLowerCase();
        final desc = (c['description'] as String? ?? '').toLowerCase();
        return id.contains(q) || label.contains(q) || desc.contains(q);
      }).toList();
    }

    return caps;
  }

  Map<String, dynamic>? getCapability(String id) => _reader.capabilityById(id);

  /// All capabilities grouped by role (derived from permissions).
  Map<String, List<Map<String, dynamic>>> getRoleCapabilities(String role) {
    final caps = listCapabilities(role: role);
    return {role: caps};
  }

  /// Find capabilities whose route matches a given path.
  List<Map<String, dynamic>> findForRoute(String path, {String? method}) {
    final route = _reader.routes.where((r) => r['path'] == path).firstOrNull;
    if (route == null) return [];
    final routeId = route['id'] as String?;
    if (routeId == null) return [];
    return _reader.capabilities.where((c) => c['route_id'] == routeId).toList();
  }

  /// Context summary for AI consumption.
  Map<String, dynamic> getAppContext() {
    final caps = _reader.capabilities;
    final categories = <String, int>{};
    for (final c in caps) {
      final cat = c['category'] as String? ?? 'general';
      categories[cat] = (categories[cat] ?? 0) + 1;
    }

    return {
      'app': _reader.app,
      'summary': {
        'total_capabilities': caps.length,
        'annotated':
            caps.where((c) => c['discovery_tier'] == 'annotated').length,
        'inferred': caps.where((c) => c['discovery_tier'] == 'inferred').length,
        'total_routes': _reader.routes.length,
        'total_workflows': _reader.workflows.length,
      },
      'categories': categories,
      'capabilities': caps,
      'generated_at': _reader.generatedAt,
    };
  }
}
