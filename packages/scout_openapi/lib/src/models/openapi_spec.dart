class OpenApiSpec {
  final String openapi;
  final OpenApiInfo info;
  final List<OpenApiServer> servers;
  final List<OpenApiTag> tags;
  final Map<String, Map<String, OpenApiOperation>> paths;
  final OpenApiComponents components;

  const OpenApiSpec({
    this.openapi = '3.0.3',
    required this.info,
    this.servers = const [],
    this.tags = const [],
    required this.paths,
    required this.components,
  });
}

class OpenApiInfo {
  final String title;
  final String version;
  final String? description;
  final OpenApiContact? contact;

  const OpenApiInfo(
      {required this.title,
      required this.version,
      this.description,
      this.contact});
}

class OpenApiContact {
  final String? name;
  final String? url;
  final String? email;

  const OpenApiContact({this.name, this.url, this.email});
}

class OpenApiServer {
  final String url;
  final String? description;

  const OpenApiServer({required this.url, this.description});
}

class OpenApiTag {
  final String name;
  final String? description;

  const OpenApiTag({required this.name, this.description});
}

class OpenApiOperation {
  final String operationId;
  final List<String> tags;
  final String? summary;
  final String? description;
  final List<OpenApiParameter> parameters;
  final OpenApiRequestBody? requestBody;
  final Map<String, OpenApiResponse> responses;
  final bool deprecated;
  final Map<String, dynamic> extensions;

  const OpenApiOperation({
    required this.operationId,
    this.tags = const [],
    this.summary,
    this.description,
    this.parameters = const [],
    this.requestBody,
    required this.responses,
    this.deprecated = false,
    this.extensions = const {},
  });
}

enum ParameterLocation { path, query, header, cookie }

class OpenApiParameter {
  final String name;
  final ParameterLocation location;
  final bool required;
  final String? description;
  final SchemaNode schema;

  const OpenApiParameter({
    required this.name,
    required this.location,
    required this.required,
    this.description,
    required this.schema,
  });
}

class OpenApiRequestBody {
  final String? description;
  final bool required;
  final Map<String, SchemaNode> content;

  const OpenApiRequestBody(
      {this.description, this.required = true, required this.content});
}

class OpenApiResponse {
  final String description;
  final Map<String, SchemaNode>? content;

  const OpenApiResponse({required this.description, this.content});
}

class OpenApiComponents {
  final Map<String, SchemaObject> schemas;

  const OpenApiComponents({this.schemas = const {}});
}

sealed class SchemaNode {
  const SchemaNode();
}

final class SchemaRef extends SchemaNode {
  final String ref;
  const SchemaRef(this.ref);
}

final class SchemaObject extends SchemaNode {
  final String? type;
  final String? format;
  final String? description;
  final bool? nullable;
  final String? defaultValue;
  final Map<String, SchemaNode>? properties;
  final List<String>? required;
  final bool? additionalPropertiesAllowed;
  final SchemaNode? additionalProperties;
  final SchemaNode? items;
  final List<String>? enumValues;
  final String? example;
  final List<SchemaNode>? allOf;
  final num? minimum;
  final num? maximum;

  const SchemaObject({
    this.type,
    this.format,
    this.description,
    this.nullable,
    this.defaultValue,
    this.properties,
    this.required,
    this.additionalPropertiesAllowed,
    this.additionalProperties,
    this.items,
    this.enumValues,
    this.example,
    this.allOf,
    this.minimum,
    this.maximum,
  });

  SchemaObject copyWith({
    String? type,
    String? format,
    String? description,
    bool? nullable,
    String? defaultValue,
    Map<String, SchemaNode>? properties,
    List<String>? required,
    bool? additionalPropertiesAllowed,
    SchemaNode? additionalProperties,
    SchemaNode? items,
    List<String>? enumValues,
    String? example,
    List<SchemaNode>? allOf,
    num? minimum,
    num? maximum,
  }) {
    return SchemaObject(
      type: type ?? this.type,
      format: format ?? this.format,
      description: description ?? this.description,
      nullable: nullable ?? this.nullable,
      defaultValue: defaultValue ?? this.defaultValue,
      properties: properties ?? this.properties,
      required: required ?? this.required,
      additionalPropertiesAllowed:
          additionalPropertiesAllowed ?? this.additionalPropertiesAllowed,
      additionalProperties: additionalProperties ?? this.additionalProperties,
      items: items ?? this.items,
      enumValues: enumValues ?? this.enumValues,
      example: example ?? this.example,
      allOf: allOf ?? this.allOf,
      minimum: minimum ?? this.minimum,
      maximum: maximum ?? this.maximum,
    );
  }
}
