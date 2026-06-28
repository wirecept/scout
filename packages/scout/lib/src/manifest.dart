/// Scout manifest model — read-only types for consuming `scout.manifest.json`.
///
/// Zero external dependencies; pure Dart.
///
/// Example:
/// ```dart
/// import 'dart:convert';
/// import 'dart:io';
/// import 'package:scout/scout.dart';
///
/// final json = jsonDecode(File('.scout/manifest.json').readAsStringSync());
/// final manifest = ScoutManifest.fromJson(json as Map<String, dynamic>);
/// print(manifest.capabilities.length);
/// ```
library scout.manifest;

import 'package:scout_annotations/scout_annotations.dart' show GdprClass;

/// Top-level Scout manifest.
class ScoutManifest {
  final String scoutVersion;
  final DateTime generatedAt;
  final ScoutApp app;
  final List<CapabilityNode> capabilities;
  final List<RouteNode> routes;
  final List<ApiEndpointNode> apiEndpoints;
  final List<SchemaNode> schemas;
  final List<PermissionNode> permissions;
  final List<FeatureFlagNode> featureFlags;
  final List<WorkflowNode> workflows;

  const ScoutManifest({
    required this.scoutVersion,
    required this.generatedAt,
    required this.app,
    required this.capabilities,
    this.routes = const [],
    this.apiEndpoints = const [],
    this.schemas = const [],
    this.permissions = const [],
    this.featureFlags = const [],
    this.workflows = const [],
  });

  factory ScoutManifest.fromJson(Map<String, dynamic> json) {
    return ScoutManifest(
      scoutVersion: json['scout_version'] as String,
      generatedAt: DateTime.parse(json['generated_at'] as String),
      app: ScoutApp.fromJson(json['app'] as Map<String, dynamic>),
      capabilities: _list(json['capabilities'], CapabilityNode.fromJson),
      routes: _list(json['routes'], RouteNode.fromJson),
      apiEndpoints: _list(json['api_endpoints'], ApiEndpointNode.fromJson),
      schemas: _list(json['schemas'], SchemaNode.fromJson),
      permissions: _list(json['permissions'], PermissionNode.fromJson),
      featureFlags: _list(json['feature_flags'], FeatureFlagNode.fromJson),
      workflows: _list(json['workflows'], WorkflowNode.fromJson),
    );
  }

  /// Capabilities available to [role] (any capability whose permissions
  /// include a permission whose roles list contains [role]).
  List<CapabilityNode> capabilitiesForRole(String role) {
    final grantedPermissions = permissions
        .where((p) => p.roles.contains(role))
        .map((p) => p.id)
        .toSet();
    return capabilities.where((c) {
      if (c.permissions.isEmpty) return true;
      return c.permissions.any(grantedPermissions.contains);
    }).toList(growable: false);
  }

  /// Find a capability by id. Returns null if not found.
  CapabilityNode? capabilityById(String id) {
    for (final c in capabilities) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Find a route by id. Returns null if not found.
  RouteNode? routeById(String id) => _findRoute(routes, id);

  Map<String, dynamic> toJson() => {
        '\$schema': 'https://scout-standard.dev/schema/v1/manifest.json',
        'scout_version': scoutVersion,
        'generated_at': generatedAt.toIso8601String(),
        'app': app.toJson(),
        'capabilities': capabilities.map((c) => c.toJson()).toList(),
        if (routes.isNotEmpty) 'routes': routes.map((r) => r.toJson()).toList(),
        if (apiEndpoints.isNotEmpty)
          'api_endpoints': apiEndpoints.map((e) => e.toJson()).toList(),
        if (schemas.isNotEmpty)
          'schemas': schemas.map((s) => s.toJson()).toList(),
        if (permissions.isNotEmpty)
          'permissions': permissions.map((p) => p.toJson()).toList(),
        if (featureFlags.isNotEmpty)
          'feature_flags': featureFlags.map((f) => f.toJson()).toList(),
        if (workflows.isNotEmpty)
          'workflows': workflows.map((w) => w.toJson()).toList(),
      };
}

class ScoutApp {
  final String name;
  final String? version;
  final String? type;
  final String? baseUrl;
  final List<String> roles;
  final String? description;
  final String? repository;

  const ScoutApp({
    required this.name,
    this.version,
    this.type,
    this.baseUrl,
    this.roles = const [],
    this.description,
    this.repository,
  });

  factory ScoutApp.fromJson(Map<String, dynamic> j) => ScoutApp(
        name: j['name'] as String,
        version: j['version'] as String?,
        type: j['type'] as String?,
        baseUrl: j['base_url'] as String?,
        roles: _strList(j['roles']),
        description: j['description'] as String?,
        repository: j['repository'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (version != null) 'version': version,
        if (type != null) 'type': type,
        if (baseUrl != null) 'base_url': baseUrl,
        if (roles.isNotEmpty) 'roles': roles,
        if (description != null) 'description': description,
        if (repository != null) 'repository': repository,
      };
}

enum DiscoveryTier { annotated, inferred, aiSuggested }

class CapabilityNode {
  final String id;
  final String label;
  final String? description;
  final String category;
  final String? verb;
  final String? subject;
  final DiscoveryTier discoveryTier;
  final double confidence;
  final String? sourceFile;
  final int? sourceLine;
  final bool requiresAuth;
  final List<String> permissions;
  final List<String> preconditions;
  final bool offlineCapable;
  final GdprClass gdpr;
  final String? owner;
  final String? analyticsEvent;
  final List<String> relatedCapabilities;
  final String? routeId;
  final List<String> apiIds;
  final String? featureFlagId;
  final AiTool? aiTool;
  final List<String> tags;

  const CapabilityNode({
    required this.id,
    required this.label,
    this.description,
    required this.category,
    this.verb,
    this.subject,
    required this.discoveryTier,
    this.confidence = 1.0,
    this.sourceFile,
    this.sourceLine,
    this.requiresAuth = true,
    this.permissions = const [],
    this.preconditions = const [],
    this.offlineCapable = false,
    this.gdpr = GdprClass.none,
    this.owner,
    this.analyticsEvent,
    this.relatedCapabilities = const [],
    this.routeId,
    this.apiIds = const [],
    this.featureFlagId,
    this.aiTool,
    this.tags = const [],
  });

  factory CapabilityNode.fromJson(Map<String, dynamic> j) => CapabilityNode(
        id: j['id'] as String,
        label: j['label'] as String,
        description: j['description'] as String?,
        category: j['category'] as String,
        verb: j['verb'] as String?,
        subject: j['subject'] as String?,
        discoveryTier:
            _discoveryTier(j['discovery_tier'] as String? ?? 'inferred'),
        confidence: (j['confidence'] as num?)?.toDouble() ?? 1.0,
        sourceFile: j['source_file'] as String?,
        sourceLine: j['source_line'] as int?,
        requiresAuth: j['requires_auth'] as bool? ?? true,
        permissions: _strList(j['permissions']),
        preconditions: _strList(j['preconditions']),
        offlineCapable: j['offline_capable'] as bool? ?? false,
        gdpr: _gdprClass(j['gdpr'] as String? ?? 'none'),
        owner: j['owner'] as String?,
        analyticsEvent: j['analytics_event'] as String?,
        relatedCapabilities: _strList(j['related_capabilities']),
        routeId: j['route_id'] as String?,
        apiIds: _strList(j['api_ids']),
        featureFlagId: j['feature_flag_id'] as String?,
        aiTool: j['ai_tool'] == null
            ? null
            : AiTool.fromJson(j['ai_tool'] as Map<String, dynamic>),
        tags: _strList(j['tags']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        if (description != null) 'description': description,
        'category': category,
        if (verb != null) 'verb': verb,
        if (subject != null) 'subject': subject,
        'discovery_tier': discoveryTier.name.replaceAllMapped(
            RegExp(r'[A-Z]'), (m) => '_${m[0]!.toLowerCase()}'),
        'confidence': confidence,
        if (sourceFile != null) 'source_file': sourceFile,
        if (sourceLine != null) 'source_line': sourceLine,
        'requires_auth': requiresAuth,
        if (permissions.isNotEmpty) 'permissions': permissions,
        if (preconditions.isNotEmpty) 'preconditions': preconditions,
        'offline_capable': offlineCapable,
        'gdpr': gdpr.name,
        if (owner != null) 'owner': owner,
        if (analyticsEvent != null) 'analytics_event': analyticsEvent,
        if (relatedCapabilities.isNotEmpty)
          'related_capabilities': relatedCapabilities,
        if (routeId != null) 'route_id': routeId,
        if (apiIds.isNotEmpty) 'api_ids': apiIds,
        if (featureFlagId != null) 'feature_flag_id': featureFlagId,
        if (aiTool != null) 'ai_tool': aiTool!.toJson(),
        if (tags.isNotEmpty) 'tags': tags,
      };
}

class AiTool {
  final String name;
  final String description;
  final Map<String, dynamic>? parameters;

  const AiTool(
      {required this.name, required this.description, this.parameters});

  factory AiTool.fromJson(Map<String, dynamic> j) => AiTool(
        name: j['name'] as String,
        description: j['description'] as String,
        parameters: j['parameters'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        if (parameters != null) 'parameters': parameters,
      };
}

class RouteNode {
  final String id;
  final String path;
  final String? name;
  final String? access;
  final List<String> pathParams;
  final List<String> queryParams;
  final String? extraType;
  final String? guard;
  final String? sourceFile;
  final List<RouteNode> children;

  const RouteNode({
    required this.id,
    required this.path,
    this.name,
    this.access,
    this.pathParams = const [],
    this.queryParams = const [],
    this.extraType,
    this.guard,
    this.sourceFile,
    this.children = const [],
  });

  factory RouteNode.fromJson(Map<String, dynamic> j) => RouteNode(
        id: j['id'] as String,
        path: j['path'] as String,
        name: j['name'] as String?,
        access: j['access'] as String?,
        pathParams: _strList(j['path_params']),
        queryParams: _strList(j['query_params']),
        extraType: j['extra_type'] as String?,
        guard: j['guard'] as String?,
        sourceFile: j['source_file'] as String?,
        children: _list(j['children'], RouteNode.fromJson),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        if (name != null) 'name': name,
        if (access != null) 'access': access,
        if (pathParams.isNotEmpty) 'path_params': pathParams,
        if (queryParams.isNotEmpty) 'query_params': queryParams,
        if (extraType != null) 'extra_type': extraType,
        if (guard != null) 'guard': guard,
        if (sourceFile != null) 'source_file': sourceFile,
        if (children.isNotEmpty)
          'children': children.map((c) => c.toJson()).toList(),
      };
}

class ApiEndpointNode {
  final String id;
  final String path;
  final String method;
  final String? summary;
  final String? description;
  final bool deprecated;
  final bool internal;
  final String? tag;
  final String? requestSchemaRef;
  final String? responseSchemaRef;
  final Map<String, String> responses;
  final String? sourceFile;

  const ApiEndpointNode({
    required this.id,
    required this.path,
    required this.method,
    this.summary,
    this.description,
    this.deprecated = false,
    this.internal = false,
    this.tag,
    this.requestSchemaRef,
    this.responseSchemaRef,
    this.responses = const {},
    this.sourceFile,
  });

  factory ApiEndpointNode.fromJson(Map<String, dynamic> j) => ApiEndpointNode(
        id: j['id'] as String,
        path: j['path'] as String,
        method: j['method'] as String,
        summary: j['summary'] as String?,
        description: j['description'] as String?,
        deprecated: j['deprecated'] as bool? ?? false,
        internal: j['internal'] as bool? ?? false,
        tag: j['tag'] as String?,
        requestSchemaRef: j['request_schema_ref'] as String?,
        responseSchemaRef: j['response_schema_ref'] as String?,
        responses: _strMap(j['responses']),
        sourceFile: j['source_file'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'method': method,
        if (summary != null) 'summary': summary,
        if (description != null) 'description': description,
        if (deprecated) 'deprecated': deprecated,
        if (internal) 'internal': internal,
        if (tag != null) 'tag': tag,
        if (requestSchemaRef != null) 'request_schema_ref': requestSchemaRef,
        if (responseSchemaRef != null) 'response_schema_ref': responseSchemaRef,
        if (responses.isNotEmpty) 'responses': responses,
        if (sourceFile != null) 'source_file': sourceFile,
      };
}

class SchemaNode {
  final String name;
  final String kind;
  final String? description;
  final String? sourceClass;
  final List<String> typeArgs;
  final bool nullable;
  final String? sourceFile;

  const SchemaNode({
    required this.name,
    required this.kind,
    this.description,
    this.sourceClass,
    this.typeArgs = const [],
    this.nullable = false,
    this.sourceFile,
  });

  factory SchemaNode.fromJson(Map<String, dynamic> j) => SchemaNode(
        name: j['name'] as String,
        kind: j['kind'] as String,
        description: j['description'] as String?,
        sourceClass: j['source_class'] as String?,
        typeArgs: _strList(j['type_args']),
        nullable: j['nullable'] as bool? ?? false,
        sourceFile: j['source_file'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'kind': kind,
        if (description != null) 'description': description,
        if (sourceClass != null) 'source_class': sourceClass,
        if (typeArgs.isNotEmpty) 'type_args': typeArgs,
        if (nullable) 'nullable': nullable,
        if (sourceFile != null) 'source_file': sourceFile,
      };
}

class PermissionNode {
  final String id;
  final String label;
  final String? description;
  final List<String> roles;
  final List<String> capabilityIds;

  const PermissionNode({
    required this.id,
    required this.label,
    this.description,
    this.roles = const [],
    this.capabilityIds = const [],
  });

  factory PermissionNode.fromJson(Map<String, dynamic> j) => PermissionNode(
        id: j['id'] as String,
        label: j['label'] as String,
        description: j['description'] as String?,
        roles: _strList(j['roles']),
        capabilityIds: _strList(j['capability_ids']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        if (description != null) 'description': description,
        if (roles.isNotEmpty) 'roles': roles,
        if (capabilityIds.isNotEmpty) 'capability_ids': capabilityIds,
      };
}

class FeatureFlagNode {
  final String id;
  final String label;
  final String? description;
  final bool defaultValue;
  final List<String> capabilityIds;
  final String? owner;

  const FeatureFlagNode({
    required this.id,
    required this.label,
    this.description,
    this.defaultValue = false,
    this.capabilityIds = const [],
    this.owner,
  });

  factory FeatureFlagNode.fromJson(Map<String, dynamic> j) => FeatureFlagNode(
        id: j['id'] as String,
        label: j['label'] as String,
        description: j['description'] as String?,
        defaultValue: j['default_value'] as bool? ?? false,
        capabilityIds: _strList(j['capability_ids']),
        owner: j['owner'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        if (description != null) 'description': description,
        'default_value': defaultValue,
        if (capabilityIds.isNotEmpty) 'capability_ids': capabilityIds,
        if (owner != null) 'owner': owner,
      };
}

class WorkflowNode {
  final String id;
  final String label;
  final String? description;
  final List<WorkflowStepNode> steps;

  const WorkflowNode({
    required this.id,
    required this.label,
    this.description,
    required this.steps,
  });

  factory WorkflowNode.fromJson(Map<String, dynamic> j) => WorkflowNode(
        id: j['id'] as String,
        label: j['label'] as String,
        description: j['description'] as String?,
        steps: _list(j['steps'], WorkflowStepNode.fromJson),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        if (description != null) 'description': description,
        'steps': steps.map((s) => s.toJson()).toList(),
      };
}

class WorkflowStepNode {
  final int order;
  final String capabilityId;
  final String? description;
  final bool optional;

  const WorkflowStepNode({
    required this.order,
    required this.capabilityId,
    this.description,
    this.optional = false,
  });

  factory WorkflowStepNode.fromJson(Map<String, dynamic> j) => WorkflowStepNode(
        order: j['order'] as int,
        capabilityId: j['capability_id'] as String,
        description: j['description'] as String?,
        optional: j['optional'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'order': order,
        'capability_id': capabilityId,
        if (description != null) 'description': description,
        if (optional) 'optional': optional,
      };
}

// ── helpers ──────────────────────────────────────────────────────────────────

List<T> _list<T>(dynamic raw, T Function(Map<String, dynamic>) fromJson) {
  if (raw == null) return const [];
  return (raw as List)
      .map((e) => fromJson(e as Map<String, dynamic>))
      .toList(growable: false);
}

List<String> _strList(dynamic raw) {
  if (raw == null) return const [];
  return (raw as List).cast<String>();
}

Map<String, String> _strMap(dynamic raw) {
  if (raw == null) return const {};
  return (raw as Map).cast<String, String>();
}

DiscoveryTier _discoveryTier(String v) => switch (v) {
      'annotated' => DiscoveryTier.annotated,
      'ai_suggested' => DiscoveryTier.aiSuggested,
      _ => DiscoveryTier.inferred,
    };

GdprClass _gdprClass(String v) => switch (v) {
      'personal' => GdprClass.personal,
      'sensitive' => GdprClass.sensitive,
      _ => GdprClass.none,
    };

RouteNode? _findRoute(List<RouteNode> routes, String id) {
  for (final r in routes) {
    if (r.id == id) return r;
    final found = _findRoute(r.children, id);
    if (found != null) return found;
  }
  return null;
}
