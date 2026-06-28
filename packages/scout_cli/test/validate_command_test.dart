import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scout_cli/scout_cli.dart';
import 'package:scout_cli/src/commands/validate_command.dart';
import 'package:test/test.dart';

String _fixturePath(String name) =>
    p.join(Directory.current.path, 'test', 'fixtures', name);

void main() {
  group('runValidate', () {
    test('returns 0 when sample manifest is perfectly linked', () {
      final reader = ManifestReader(path: _fixturePath('sample_manifest.json'));
      reader.load();
      // sample_manifest is now fully valid, should pass.
      expect(runValidate(reader), 0);
    });

    test('returns 0 for a fully linked manifest', () {
      final tmp = _writeTemp({
        r'$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
        'scout_version': '1.0',
        'generated_at': '2026-06-21T10:00:00Z',
        'app': {'name': 'Test', 'version': '0.0.1', 'type': 'flutter_mobile'},
        'capabilities': [
          {
            'id': 'view_home',
            'label': 'View Home',
            'category': 'general',
            'description': 'View the home page.',
            'discovery_tier': 'annotated',
            'confidence': 1.0,
            'requires_auth': false,
            'route_id': 'home_route',
            'offline_capable': false,
          }
        ],
        'routes': [
          {'id': 'home_route', 'path': '/', 'access': 'public'},
        ],
      });

      final reader = ManifestReader(path: tmp.path);
      reader.load();
      final result = runValidate(reader);
      tmp.deleteSync();

      expect(result, 0);
    });

    test('returns 0 when all authenticated routes have capabilities', () {
      final tmp = _writeTemp({
        r'$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
        'scout_version': '1.0',
        'generated_at': '2026-06-21T10:00:00Z',
        'app': {'name': 'Test', 'version': '0.0.1', 'type': 'flutter_mobile'},
        'capabilities': [
          {
            'id': 'view_profile',
            'label': 'View Profile',
            'category': 'account',
            'discovery_tier': 'annotated',
            'confidence': 1.0,
            'description': 'Shows user profile.',
            'requires_auth': true,
            'route_id': 'profile_route',
            'offline_capable': false,
          }
        ],
        'routes': [
          {
            'id': 'profile_route',
            'path': '/profile',
            'access': 'authenticated'
          },
        ],
      });

      final reader = ManifestReader(path: tmp.path);
      reader.load();
      final result = runValidate(reader);
      tmp.deleteSync();

      expect(result, 0);
    });
  });
}

File _writeTemp(Map<String, dynamic> data) {
  const encoder = JsonEncoder.withIndent('  ');
  final tmp = File(
    p.join(Directory.systemTemp.path,
        'scout_test_${DateTime.now().millisecondsSinceEpoch}.json'),
  );
  tmp.writeAsStringSync(encoder.convert(data));
  return tmp;
}
