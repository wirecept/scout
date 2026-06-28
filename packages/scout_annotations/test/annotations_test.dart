import 'package:scout_annotations/scout_annotations.dart';
import 'package:test/test.dart';

void main() {
  group('Capability', () {
    test('const construction with required fields', () {
      const cap = Capability(
        id: 'view_attendance',
        label: 'View Attendance',
        category: 'academic',
      );
      expect(cap.id, 'view_attendance');
      expect(cap.label, 'View Attendance');
      expect(cap.category, 'academic');
      expect(cap.description, isNull);
      expect(cap.permissions, isEmpty);
      expect(cap.preconditions, isEmpty);
      expect(cap.relatedCapabilities, isEmpty);
      expect(cap.gdpr, GdprClass.none);
      expect(cap.offlineCapable, isFalse);
    });

    test('const construction with all fields', () {
      const cap = Capability(
        id: 'mark_attendance',
        label: 'Mark Attendance',
        category: 'academic',
        description: 'Record attendance for a session.',
        permissions: ['attendance:write'],
        preconditions: ['authenticated_user'],
        relatedCapabilities: ['view_attendance'],
        analyticsEvent: 'attendance_marked',
        owner: 'academic-team',
        gdpr: GdprClass.personal,
        offlineCapable: true,
      );
      expect(cap.permissions, ['attendance:write']);
      expect(cap.preconditions, ['authenticated_user']);
      expect(cap.relatedCapabilities, ['view_attendance']);
      expect(cap.analyticsEvent, 'attendance_marked');
      expect(cap.owner, 'academic-team');
      expect(cap.gdpr, GdprClass.personal);
      expect(cap.offlineCapable, isTrue);
    });
  });

  group('GdprClass', () {
    test('has three values', () {
      expect(GdprClass.values, hasLength(3));
      expect(
          GdprClass.values,
          containsAll(
              [GdprClass.none, GdprClass.personal, GdprClass.sensitive]));
    });
  });

  group('Permission', () {
    test('const construction with required fields', () {
      const perm =
          Permission(id: 'attendance:write', label: 'Write Attendance');
      expect(perm.id, 'attendance:write');
      expect(perm.label, 'Write Attendance');
      expect(perm.description, isNull);
      expect(perm.roles, isEmpty);
    });

    test('const construction with all fields', () {
      const perm = Permission(
        id: 'attendance:write',
        label: 'Write Attendance',
        description: 'Allows recording attendance.',
        roles: ['teacher', 'admin'],
      );
      expect(perm.roles, ['teacher', 'admin']);
    });
  });

  group('Workflow', () {
    test('const construction', () {
      const wf = Workflow(
        id: 'fee_payment_workflow',
        label: 'Pay Fees',
        steps: [
          WorkflowStep(order: 1, capabilityId: 'view_fee_structure'),
          WorkflowStep(order: 2, capabilityId: 'pay_fees_online'),
        ],
      );
      expect(wf.id, 'fee_payment_workflow');
      expect(wf.steps, hasLength(2));
      expect(wf.steps.first.order, 1);
      expect(wf.steps.first.capabilityId, 'view_fee_structure');
      expect(wf.steps.first.optional, isFalse);
    });

    test('WorkflowStep optional defaults to false', () {
      const step = WorkflowStep(order: 1, capabilityId: 'view_receipt');
      expect(step.optional, isFalse);
    });
  });

  group('FeatureFlag', () {
    test('const construction with required fields', () {
      const flag = FeatureFlag(id: 'new_ui', label: 'New UI');
      expect(flag.id, 'new_ui');
      expect(flag.label, 'New UI');
      expect(flag.description, isNull);
      expect(flag.defaultValue, isFalse);
      expect(flag.owner, isNull);
    });

    test('const construction with all fields', () {
      const flag = FeatureFlag(
        id: 'bulk_attendance',
        label: 'Bulk Attendance',
        description: 'Allows marking attendance for multiple students at once.',
        defaultValue: true,
        owner: 'attendance-team',
      );
      expect(flag.defaultValue, isTrue);
      expect(flag.owner, 'attendance-team');
    });
  });

  group('Owner', () {
    test('const construction', () {
      const owner = Owner('payments-team');
      expect(owner.value, 'payments-team');
    });

    test('accepts email', () {
      const owner = Owner('alice@example.com');
      expect(owner.value, 'alice@example.com');
    });
  });
}
