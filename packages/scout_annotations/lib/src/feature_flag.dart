/// Declares a feature flag that gates a capability or screen.
///
/// Use on the class that is conditionally rendered, or alongside a
/// `@Capability` annotation on the same class.
///
/// ```dart
/// @FeatureFlag(
///   id: 'new_attendance_ui',
///   label: 'New Attendance UI',
///   defaultValue: false,
/// )
/// @Capability(id: 'mark_attendance', label: 'Mark Attendance', category: 'attendance')
/// class AttendanceScreen extends StatelessWidget { ... }
/// ```
class FeatureFlag {
  /// Unique snake_case identifier for this flag (e.g. 'new_attendance_ui').
  final String id;

  /// Human-readable display name.
  final String label;

  /// Plain-English description of what this flag enables.
  final String? description;

  /// Default value when the flag backend is unavailable.
  final bool defaultValue;

  /// Team or individual responsible for this flag.
  final String? owner;

  const FeatureFlag({
    required this.id,
    required this.label,
    this.description,
    this.defaultValue = false,
    this.owner,
  });
}
