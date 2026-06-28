import 'package:scout/scout.dart';
import 'package:test/test.dart';

void main() {
  group('ScoutManifest', () {
    final sampleJson = {
      '\$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
      'scout_version': '1.0',
      'generated_at': '2026-06-21T10:00:00Z',
      'app': {
        'name': 'School Management System',
        'version': '3.14.1',
        'type': 'flutter_mobile',
        'base_url': 'https://api.example.com',
        'roles': ['student', 'teacher', 'admin'],
      },
      'capabilities': [
        {
          'id': 'mark_attendance',
          'label': 'Mark Attendance',
          'category': 'Attendance Management',
          'description': 'Record attendance for a class session.',
          'discovery_tier': 'annotated',
          'confidence': 1.0,
          'requires_auth': true,
          'permissions': ['attendance:write'],
          'preconditions': ['authenticated_user'],
          'gdpr': 'none',
        },
        {
          'id': 'view_attendance',
          'label': 'View Attendance',
          'category': 'Attendance Management',
          'discovery_tier': 'inferred',
          'confidence': 0.85,
          'permissions': ['attendance:read'],
          'gdpr': 'personal',
        },
      ],
      'permissions': [
        {
          'id': 'attendance:write',
          'label': 'Write Attendance',
          'roles': ['teacher', 'admin'],
          'capability_ids': ['mark_attendance'],
        },
        {
          'id': 'attendance:read',
          'label': 'Read Attendance',
          'roles': ['student', 'teacher', 'admin'],
          'capability_ids': ['view_attendance'],
        },
      ],
      'workflows': [
        {
          'id': 'attendance_workflow',
          'label': 'Record and Review Attendance',
          'steps': [
            {'order': 1, 'capability_id': 'mark_attendance'},
            {'order': 2, 'capability_id': 'view_attendance', 'optional': true},
          ],
        },
      ],
    };

    test('fromJson parses top-level fields', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      expect(manifest.scoutVersion, '1.0');
      expect(manifest.generatedAt, DateTime.parse('2026-06-21T10:00:00Z'));
      expect(manifest.capabilities, hasLength(2));
      expect(manifest.permissions, hasLength(2));
      expect(manifest.workflows, hasLength(1));
    });

    test('fromJson parses app', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      expect(manifest.app.name, 'School Management System');
      expect(manifest.app.version, '3.14.1');
      expect(manifest.app.roles, ['student', 'teacher', 'admin']);
    });

    test('fromJson parses CapabilityNode', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      final cap = manifest.capabilities.first;
      expect(cap.id, 'mark_attendance');
      expect(cap.label, 'Mark Attendance');
      expect(cap.discoveryTier, DiscoveryTier.annotated);
      expect(cap.confidence, 1.0);
      expect(cap.permissions, ['attendance:write']);
      expect(cap.gdpr, GdprClass.none);
    });

    test('fromJson parses inferred discovery tier', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      final cap = manifest.capabilities[1];
      expect(cap.discoveryTier, DiscoveryTier.inferred);
      expect(cap.confidence, 0.85);
      expect(cap.gdpr, GdprClass.personal);
    });

    test('fromJson parses WorkflowNode with steps', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      final wf = manifest.workflows.first;
      expect(wf.id, 'attendance_workflow');
      expect(wf.steps, hasLength(2));
      expect(wf.steps.first.order, 1);
      expect(wf.steps.first.capabilityId, 'mark_attendance');
      expect(wf.steps.last.optional, isTrue);
    });

    test('capabilitiesForRole filters by permissions', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      final studentCaps = manifest.capabilitiesForRole('student');
      expect(studentCaps.map((c) => c.id), contains('view_attendance'));
      expect(studentCaps.map((c) => c.id), isNot(contains('mark_attendance')));

      final teacherCaps = manifest.capabilitiesForRole('teacher');
      expect(teacherCaps.map((c) => c.id),
          containsAll(['mark_attendance', 'view_attendance']));
    });

    test('capabilityById returns correct capability', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      expect(
          manifest.capabilityById('mark_attendance')?.label, 'Mark Attendance');
      expect(manifest.capabilityById('nonexistent'), isNull);
    });

    test('defaults for optional list fields', () {
      final manifest = ScoutManifest.fromJson({
        '\$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
        'scout_version': '1.0',
        'generated_at': '2026-06-21T10:00:00Z',
        'app': {'name': 'Minimal App'},
        'capabilities': [],
      });
      expect(manifest.routes, isEmpty);
      expect(manifest.schemas, isEmpty);
      expect(manifest.featureFlags, isEmpty);
    });

    test('toJson round-trips through fromJson', () {
      final manifest = ScoutManifest.fromJson(sampleJson);
      final serialized = manifest.toJson();
      final restored = ScoutManifest.fromJson(serialized);
      expect(restored.scoutVersion, manifest.scoutVersion);
      expect(restored.capabilities.length, manifest.capabilities.length);
      expect(restored.capabilities.first.id, manifest.capabilities.first.id);
    });
  });
}
