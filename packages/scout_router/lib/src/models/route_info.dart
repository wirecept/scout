class FieldEntry {
  final String name;
  final String type;
  final bool required;
  const FieldEntry(
      {required this.name, required this.type, required this.required});
}

class RouteInfo {
  final String fullPath;
  final String? name;

  /// Access level label, e.g. `'public'`, `'authenticated'`, `'admin'`.
  /// Value comes from the `access_levels` / `path_prefix_rules` config in
  /// `build.yaml`; defaults to the `default_access` option.
  final String access;

  final List<String> pathParams;
  final List<String> queryParams;

  /// Dart type name of `state.extra`, e.g. `CheckoutArgs`.
  final String? extraTypeName;

  /// Resolved public fields of [extraTypeName]. Empty when the class wasn't
  /// found in the model scan path.
  final List<FieldEntry> extraFields;

  /// Guard function identifiers extracted from the `redirect:` parameter.
  /// Named function references produce their identifier (e.g. `_requireAuth`),
  /// static method references produce `ClassName.methodName`, and inline
  /// closures produce `<inline>`.
  final List<String> guards;

  final List<RouteInfo> children;

  const RouteInfo({
    required this.fullPath,
    this.name,
    required this.access,
    required this.pathParams,
    required this.queryParams,
    this.extraTypeName,
    required this.extraFields,
    this.guards = const [],
    required this.children,
  });
}
