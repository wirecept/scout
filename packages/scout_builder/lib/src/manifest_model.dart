/// Data models for the scout.manifest.json capability graph.
library;

enum DiscoveryTier {
  /// Declared via @Capability annotation — ground truth.
  annotated,

  /// Inferred from route/endpoint name patterns — lower confidence.
  inferred,
}

class ManifestCapability {
  final String id;
  final String label;
  final String category;
  final String? description;
  final DiscoveryTier discoveryTier;
  final double confidence;

  /// Relative path to the source file that defined or triggered this capability.
  final String? sourceFile;

  final bool requiresAuth;
  final List<String> permissions;
  final List<String> preconditions;
  final bool offlineCapable;

  /// ID of the linked route in `routes` section (matches ManifestRoute.id).
  final String? routeId;

  /// Operation IDs of linked API endpoints from dart_openapi_gen output.
  final List<String> apiIds;

  final String? owner;

  /// 'none' | 'personal' | 'sensitive'
  final String gdprClass;

  final String? analyticsEvent;
  final List<String> relatedCapabilities;

  const ManifestCapability({
    required this.id,
    required this.label,
    required this.category,
    this.description,
    required this.discoveryTier,
    required this.confidence,
    this.sourceFile,
    required this.requiresAuth,
    this.permissions = const [],
    this.preconditions = const [],
    this.offlineCapable = false,
    this.routeId,
    this.apiIds = const [],
    this.owner,
    this.gdprClass = 'none',
    this.analyticsEvent,
    this.relatedCapabilities = const [],
  });

  ManifestCapability copyWith({
    String? id,
    String? label,
    String? category,
    String? description,
    DiscoveryTier? discoveryTier,
    double? confidence,
    String? sourceFile,
    bool? requiresAuth,
    List<String>? permissions,
    List<String>? preconditions,
    bool? offlineCapable,
    String? routeId,
    List<String>? apiIds,
    String? owner,
    String? gdprClass,
    String? analyticsEvent,
    List<String>? relatedCapabilities,
  }) {
    return ManifestCapability(
      id: id ?? this.id,
      label: label ?? this.label,
      category: category ?? this.category,
      description: description ?? this.description,
      discoveryTier: discoveryTier ?? this.discoveryTier,
      confidence: confidence ?? this.confidence,
      sourceFile: sourceFile ?? this.sourceFile,
      requiresAuth: requiresAuth ?? this.requiresAuth,
      permissions: permissions ?? this.permissions,
      preconditions: preconditions ?? this.preconditions,
      offlineCapable: offlineCapable ?? this.offlineCapable,
      routeId: routeId ?? this.routeId,
      apiIds: apiIds ?? this.apiIds,
      owner: owner ?? this.owner,
      gdprClass: gdprClass ?? this.gdprClass,
      analyticsEvent: analyticsEvent ?? this.analyticsEvent,
      relatedCapabilities: relatedCapabilities ?? this.relatedCapabilities,
    );
  }
}

class ManifestRoute {
  final String id;
  final String path;
  final String? name;
  final String access;
  final List<String> pathParams;
  final List<String> queryParams;
  final List<String> guards;
  final String? extraTypeName;

  const ManifestRoute({
    required this.id,
    required this.path,
    required this.access,
    this.name,
    this.pathParams = const [],
    this.queryParams = const [],
    this.guards = const [],
    this.extraTypeName,
  });
}

class ManifestWorkflow {
  final String id;
  final String label;
  final String? description;
  final List<ManifestWorkflowStep> steps;

  const ManifestWorkflow({
    required this.id,
    required this.label,
    this.description,
    required this.steps,
  });
}

class ManifestWorkflowStep {
  final int order;
  final String capabilityId;
  final String? description;
  final bool optional;

  const ManifestWorkflowStep({
    required this.order,
    required this.capabilityId,
    this.description,
    this.optional = false,
  });
}
