/// Scout build_runner plugin.
///
/// Produces `scout.manifest.json` from @Capability annotations, go_router
/// routes, and API endpoints at compile time.
///
/// Configure in `build.yaml`:
/// ```yaml
/// targets:
///   $default:
///     builders:
///       scout_builder:
///         options:
///           app_name: "My App"
///           app_version: "1.0.0"
///           router_file: "lib/router.dart"
///           router_class: "AppRouter"
///           scan_path: "lib/**/*.dart"
/// ```
library scout_builder;

export 'src/scout_builder.dart' show scoutBuilder;
