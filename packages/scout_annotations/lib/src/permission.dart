/// Declares a named permission that capabilities can reference.
///
/// Define permissions centrally so Scout can build a complete permission
/// registry and validate that every `@Capability(permissions: [...])` entry
/// references a declared permission.
///
/// ```dart
/// @Permission(
///   id: 'attendance:write',
///   label: 'Write Attendance',
///   description: 'Allows recording and updating attendance records.',
///   roles: ['teacher', 'admin'],
/// )
/// class AttendanceWritePermission {}
/// ```
class Permission {
  /// Unique identifier. Convention: `resource:action` (e.g. `attendance:write`).
  final String id;

  /// Human-readable name for dashboards and audit reports.
  final String label;

  /// Plain-English description of what this permission grants.
  final String? description;

  /// Roles that hold this permission by default.
  /// Scout uses this to generate the permission matrix in `scout audit`.
  final List<String> roles;

  const Permission({
    required this.id,
    required this.label,
    this.description,
    this.roles = const [],
  });
}
