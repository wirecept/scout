/// Scout Application Capability Intelligence Platform — annotations library.
///
/// Zero runtime dependencies. Safe to include in production Flutter code.
///
/// Usage:
/// ```dart
/// import 'package:scout_annotations/scout_annotations.dart';
///
/// @Capability(
///   id: 'view_attendance',
///   label: 'View Attendance',
///   category: 'academic',
/// )
/// class AttendanceScreen extends StatelessWidget { ... }
/// ```
library scout_annotations;

export 'src/capability.dart';
export 'src/feature_flag.dart';
export 'src/owner.dart';
export 'src/permission.dart';
export 'src/workflow.dart';
