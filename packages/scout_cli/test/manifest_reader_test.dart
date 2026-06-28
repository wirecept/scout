import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scout_cli/scout_cli.dart';
import 'package:test/test.dart';

String _fixturePath(String name) =>
    p.join(Directory.current.path, 'test', 'fixtures', name);

void main() {
  late ManifestReader reader;

  setUp(() {
    reader = ManifestReader(path: _fixturePath('sample_manifest.json'));
    reader.load();
  });

  group('ManifestReader.load', () {
    test('throws StateError when file missing', () {
      final r = ManifestReader(path: '/nonexistent/path/manifest.json');
      expect(r.load, throwsStateError);
    });

    test('loads app metadata', () {
      expect(reader.app['name'], 'School App');
      expect(reader.app['version'], '1.0.0');
    });

    test('loads generated_at', () {
      expect(reader.generatedAt, '2026-06-21T10:00:00Z');
    });

    test('loads scout_version', () {
      expect(reader.scoutVersion, '1.0');
    });
  });

  group('ManifestReader.capabilities', () {
    test('returns all capabilities', () {
      expect(reader.capabilities, hasLength(4));
    });

    test('capabilityById returns correct entry', () {
      final cap = reader.capabilityById('mark_attendance');
      expect(cap, isNotNull);
      expect(cap!['label'], 'Mark Attendance');
    });

    test('capabilityById returns null for unknown id', () {
      expect(reader.capabilityById('nonexistent'), isNull);
    });
  });

  group('ManifestReader.routes', () {
    test('returns all routes', () {
      expect(reader.routes, hasLength(4));
    });
  });

  group('ManifestReader.capabilitiesForRole', () {
    test('filters by permission containing role name', () {
      final studentCaps = reader.capabilitiesForRole('student');
      expect(studentCaps.map((c) => c['id']), contains('view_attendance'));
      expect(
          studentCaps.map((c) => c['id']), isNot(contains('mark_attendance')));
    });

    test('teacher has both view and mark attendance', () {
      final teacherCaps = reader.capabilitiesForRole('teacher');
      final ids = teacherCaps.map((c) => c['id']).toList();
      expect(ids, contains('view_attendance'));
      expect(ids, contains('mark_attendance'));
    });
  });
}
