import 'dart:convert';
import 'dart:io';

/// Loads and provides access to scout.manifest.json.
class ManifestReader {
  static const _defaultPath = 'scout.manifest.json';

  final String path;
  late final Map<String, dynamic> _data;

  ManifestReader({this.path = _defaultPath});

  void load() {
    final file = File(path);
    if (!file.existsSync()) {
      throw StateError(
        'scout.manifest.json not found at "$path".\n'
        'Run: dart run build_runner build',
      );
    }
    _data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  Map<String, dynamic> get raw => _data;

  List<Map<String, dynamic>> get capabilities =>
      (_data['capabilities'] as List? ?? []).cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get routes =>
      (_data['routes'] as List? ?? []).cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get workflows =>
      (_data['workflows'] as List? ?? []).cast<Map<String, dynamic>>();

  Map<String, dynamic> get app =>
      (_data['app'] as Map?)?.cast<String, dynamic>() ?? {};

  String get generatedAt => _data['generated_at'] as String? ?? '';
  String get scoutVersion => _data['scout_version'] as String? ?? '';

  List<Map<String, dynamic>> capabilitiesForRole(String role) {
    return capabilities.where((c) {
      final perms = (c['permissions'] as List? ?? []).cast<String>();
      return perms.any((p) => p.contains(role));
    }).toList();
  }

  Map<String, dynamic>? capabilityById(String id) {
    try {
      return capabilities.firstWhere((c) => c['id'] == id);
    } catch (_) {
      return null;
    }
  }
}
