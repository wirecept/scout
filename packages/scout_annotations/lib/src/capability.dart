/// Marks a Flutter screen widget or service method as a named app capability.
///
/// Capabilities are the structured, machine-readable descriptions of what a
/// user can accomplish in an application. Scout reads these annotations at
/// build time to produce a [scout.manifest.json] capability graph.
///
/// Place on screen widget classes or service method declarations:
/// ```dart
/// @Capability(
///   id: 'view_attendance',
///   label: 'View Attendance',
///   category: 'academic',
///   description: 'Shows subject-wise attendance summary for selected semester.',
///   permissions: ['attendance:read'],
/// )
/// class AttendanceScreen extends StatelessWidget { ... }
/// ```
class Capability {
  /// Unique snake_case identifier. Must be globally unique within the app.
  /// Convention: verb_noun (e.g. `view_attendance`, `mark_attendance`).
  final String id;

  /// Human-readable display name for the capability.
  final String label;

  /// Functional category grouping (e.g. 'attendance', 'leave', 'fees').
  final String category;

  /// Plain-English description of what the user can accomplish.
  /// Used by AI systems to understand and route requests.
  final String? description;

  /// Permission identifiers required to access this capability.
  /// Convention: resource:action (e.g. `attendance:write`).
  final List<String> permissions;

  /// Precondition state keys that must be true before this capability
  /// can be invoked (e.g. `['authenticated_user', 'selected_semester']`).
  final List<String> preconditions;

  /// IDs of related capabilities for AI navigation hints.
  final List<String> relatedCapabilities;

  /// Analytics event name emitted when this capability is used.
  final String? analyticsEvent;

  /// Team or individual responsible for maintaining this capability.
  /// Used by Scout diff to notify the right owner of breaking changes.
  final String? owner;

  /// Whether this capability accesses personally identifiable information.
  /// When true, Scout includes this capability in GDPR Article 30 records.
  final GdprClass gdpr;

  /// Whether this capability can function without a network connection.
  final bool offlineCapable;

  const Capability({
    required this.id,
    required this.label,
    required this.category,
    this.description,
    this.permissions = const [],
    this.preconditions = const [],
    this.relatedCapabilities = const [],
    this.analyticsEvent,
    this.owner,
    this.gdpr = GdprClass.none,
    this.offlineCapable = false,
  });
}

/// GDPR data classification for a capability.
enum GdprClass {
  /// Capability does not access personal data.
  none,

  /// Capability accesses personal data (name, email, address, etc.).
  personal,

  /// Capability accesses special-category data (health, biometrics, etc.).
  sensitive,
}
