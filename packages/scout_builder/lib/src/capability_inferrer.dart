import 'manifest_model.dart';

// Tier 1: infer capability IDs and labels from route names and paths.

class CapabilityInferrer {
  // Verb prefixes mapped from HTTP method or common route name prefixes.
  static const _verbPrefixes = [
    'view',
    'show',
    'display',
    'list',
    'browse',
    'search',
    'find',
    'create',
    'add',
    'new',
    'upload',
    'submit',
    'edit',
    'update',
    'modify',
    'change',
    'set',
    'delete',
    'remove',
    'cancel',
    'archive',
    'mark',
    'toggle',
    'approve',
    'reject',
    'assign',
    'download',
    'export',
    'import',
    'generate',
    'print',
    'pay',
    'checkout',
    'apply',
    'request',
    'send',
    'login',
    'logout',
    'register',
    'verify',
    'reset',
  ];

  static const _screenSuffixes = [
    'screen',
    'page',
    'view',
    'widget',
    'panel',
    'tab',
    'dialog',
  ];

  static const _ignoredSegments = {
    '',
    'index',
    'home',
    'main',
    'app',
  };

  /// Infers a capability from a single flat route.
  /// Returns null for routes that can't produce a meaningful capability.
  ManifestCapability? infer(ManifestRoute route) {
    final id = _inferId(route);
    if (id == null) return null;

    final label = _inferLabel(id);
    final verb = _extractVerb(id);
    final subject = _extractSubject(id, verb);
    final category = _inferCategory(route.path, subject);
    final requiresAuth = route.access != 'public';
    final confidence = _scoreConfidence(route, id);

    return ManifestCapability(
      id: id,
      label: label,
      category: category,
      discoveryTier: DiscoveryTier.inferred,
      confidence: confidence,
      requiresAuth: requiresAuth,
      routeId: route.id,
    );
  }

  String? _inferId(ManifestRoute route) {
    // Prefer named routes: 'markAttendancePage' → 'mark_attendance'
    if (route.name != null && route.name!.isNotEmpty) {
      final fromName = _camelToSnake(_stripScreenSuffix(route.name!));
      if (fromName.isNotEmpty && !_ignoredSegments.contains(fromName)) {
        return fromName;
      }
    }

    // Fall back to path: '/attendance/mark' → 'mark_attendance'
    final segments = route.path
        .split('/')
        .where((s) => s.isNotEmpty && !s.startsWith(':') && !s.startsWith('{'))
        .where((s) => !_ignoredSegments.contains(s))
        .toList();

    if (segments.isEmpty) return null;

    // Reverse order if last segment is a verb: /attendance/mark → mark_attendance
    if (segments.length >= 2) {
      final last = segments.last.replaceAll('-', '_');
      final second = segments[segments.length - 2].replaceAll('-', '_');
      if (_verbPrefixes.contains(last)) {
        return '${last}_$second';
      }
      // First segment is a verb: /mark/attendance
      final first = segments.first.replaceAll('-', '_');
      if (_verbPrefixes.contains(first) && segments.length == 2) {
        return '${first}_$second';
      }
    }

    // Single segment or compound path → join with underscores
    final joined = segments.map((s) => s.replaceAll('-', '_')).join('_');
    return joined.isEmpty ? null : joined;
  }

  String _inferLabel(String id) {
    return id
        .split('_')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  String _inferCategory(String path, String subject) {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return 'general';
    // Use the first non-param path segment as category
    for (final seg in segments) {
      if (!seg.startsWith(':') && !seg.startsWith('{')) {
        return seg.replaceAll('-', '_');
      }
    }
    return subject.isNotEmpty ? subject : 'general';
  }

  String _extractVerb(String id) {
    final parts = id.split('_');
    if (parts.isNotEmpty && _verbPrefixes.contains(parts.first)) {
      return parts.first;
    }
    return 'view';
  }

  String _extractSubject(String id, String verb) {
    final parts = id.split('_');
    final withoutVerb = parts.first == verb ? parts.skip(1).toList() : parts;
    return withoutVerb.join('_');
  }

  double _scoreConfidence(ManifestRoute route, String id) {
    var score = 0.5;
    // Named route with clear verb-noun structure boosts confidence
    if (route.name != null) score += 0.15;
    final parts = id.split('_');
    if (parts.length >= 2 && _verbPrefixes.contains(parts.first)) score += 0.1;
    // Shorter paths are usually cleaner
    final depth = route.path.split('/').where((s) => s.isNotEmpty).length;
    if (depth <= 2) score += 0.05;
    // Path params reduce confidence (more dynamic, harder to infer intent)
    if (route.pathParams.isNotEmpty) score -= 0.05;
    return score.clamp(0.0, 1.0);
  }

  String _stripScreenSuffix(String name) {
    var lower = name.toLowerCase();
    for (final suffix in _screenSuffixes) {
      if (lower.endsWith(suffix) && lower.length > suffix.length) {
        return name.substring(0, name.length - suffix.length);
      }
    }
    return name;
  }

  String _camelToSnake(String input) {
    return input
        .replaceAllMapped(
            RegExp(r'([A-Z])'), (m) => '_${m.group(1)!.toLowerCase()}')
        .replaceAll(RegExp(r'^_'), '')
        .replaceAll(RegExp(r'_+'), '_')
        .toLowerCase();
  }
}
