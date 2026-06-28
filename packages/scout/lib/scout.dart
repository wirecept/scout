/// Scout — Application Capability Intelligence Platform.
///
/// Single import for annotating your Flutter/Dart application's capabilities
/// **and** for reading the generated `scout.manifest.json` programmatically.
///
/// ## Annotating capabilities
///
/// ```dart
/// import 'package:scout/scout.dart';
///
/// @Capability(
///   id: 'view_attendance',
///   label: 'View Attendance',
///   category: 'academic',
///   description: 'Shows subject-wise attendance summary for the selected semester.',
///   permissions: ['attendance:read'],
///   preconditions: ['authenticated_user'],
/// )
/// class AttendanceScreen extends StatelessWidget { ... }
/// ```
///
/// Then run:
/// ```sh
/// scout scan   # generates .scout/manifest.json
/// scout serve  # starts MCP + REST server on localhost:4242
/// ```
///
/// ## Reading the manifest
///
/// ```dart
/// import 'dart:convert';
/// import 'dart:io';
/// import 'package:scout/scout.dart';
///
/// final json = jsonDecode(File('.scout/manifest.json').readAsStringSync());
/// final manifest = ScoutManifest.fromJson(json as Map<String, dynamic>);
///
/// final teacherCapabilities = manifest.capabilitiesForRole('teacher');
/// print('Teacher can: ${teacherCapabilities.map((c) => c.label).join(', ')}');
/// ```
///
/// ## Annotations available
///
/// | Annotation | Use on | Purpose |
/// |---|---|---|
/// | `@Capability` | screen classes, service methods | Declare a named user capability |
/// | `@Permission` | any class | Declare a named permission |
/// | `@Workflow` | any class | Declare a multi-step capability flow |
/// | `@FeatureFlag` | screen classes | Declare a feature flag |
/// | `@Owner` | any class/file | Declare team ownership |
///
/// ## What is Scout?
///
/// Scout transforms your Flutter app into a machine-readable capability graph
/// at compile time, with zero runtime overhead. The resulting
/// `.scout/manifest.json` is consumed by AI coding assistants, CI pipelines,
/// compliance tooling, and the Scout MCP server.
///
/// **Package breakdown** (all published to pub.dev):
/// - `scout`              — this package: annotations + manifest model
/// - `scout_annotations`  — annotations only (zero deps; use when you only need annotations)
/// - `scout_openapi`      — OpenAPI 3.0 spec generator (build_runner plugin)
/// - `scout_router`       — go_router route manifest generator (build_runner plugin)
/// - `scout_builder`      — orchestrates all analysis passes, emits manifest.json
/// - `scout_cli`          — the `scout` command-line tool
/// - `scout_mcp`          — MCP + REST server for AI agent integration
library scout;

// Annotations — re-exported from scout_annotations for a single-package experience.
export 'package:scout_annotations/scout_annotations.dart';

// Manifest model — read/write scout.manifest.json with typed Dart objects.
export 'src/manifest.dart';
