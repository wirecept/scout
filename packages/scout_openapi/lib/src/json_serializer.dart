// ignore_for_file: prefer_final_locals, no_leading_underscores_for_local_identifiers, prefer_adjacent_string_concatenation, curly_braces_in_flow_control_structures
import 'dart:convert';

import 'models/openapi_spec.dart';

/// Serializes an [OpenApiSpec] to a JSON string compatible with OpenAPI 3.0.3.
class JsonSerializer {
  String serialize(OpenApiSpec spec) {
    final map = _specToMap(spec);
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Map<String, dynamic> _specToMap(OpenApiSpec spec) {
    final map = <String, dynamic>{
      'openapi': spec.openapi,
      'info': _infoToMap(spec.info),
    };

    if (spec.servers.isNotEmpty) {
      map['servers'] = spec.servers.map(_serverToMap).toList();
    }

    if (spec.tags.isNotEmpty) {
      map['tags'] = spec.tags.map(_tagToMap).toList();
    }

    final sortedPaths = spec.paths.keys.toList()..sort();
    final pathsMap = <String, dynamic>{};
    const methodOrder = [
      'get',
      'post',
      'put',
      'patch',
      'delete',
      'head',
      'options'
    ];
    for (final path in sortedPaths) {
      final methods = spec.paths[path]!;
      final sortedMethods = methods.keys.toList()
        ..sort(
            (a, b) => methodOrder.indexOf(a).compareTo(methodOrder.indexOf(b)));
      final pathMap = <String, dynamic>{};
      for (final method in sortedMethods) {
        pathMap[method] = _operationToMap(methods[method]!);
      }
      pathsMap[path] = pathMap;
    }
    map['paths'] = pathsMap;

    if (spec.components.schemas.isNotEmpty) {
      final sortedSchemas = spec.components.schemas.keys.toList()..sort();
      final schemasMap = <String, dynamic>{};
      for (final name in sortedSchemas) {
        schemasMap[name] = _schemaObjectToMap(spec.components.schemas[name]!);
      }
      map['components'] = {'schemas': schemasMap};
    }

    return map;
  }

  Map<String, dynamic> _infoToMap(OpenApiInfo info) {
    final map = <String, dynamic>{
      'title': info.title,
      'version': info.version,
    };
    if (info.description != null) map['description'] = info.description;
    if (info.contact != null) {
      final c = info.contact!;
      final contactMap = <String, dynamic>{};
      if (c.name != null) contactMap['name'] = c.name;
      if (c.url != null) contactMap['url'] = c.url;
      if (c.email != null) contactMap['email'] = c.email;
      if (contactMap.isNotEmpty) map['contact'] = contactMap;
    }
    return map;
  }

  Map<String, dynamic> _serverToMap(OpenApiServer s) {
    final map = <String, dynamic>{'url': s.url};
    if (s.description != null) map['description'] = s.description;
    return map;
  }

  Map<String, dynamic> _tagToMap(OpenApiTag t) {
    final map = <String, dynamic>{'name': t.name};
    if (t.description != null) map['description'] = t.description;
    return map;
  }

  Map<String, dynamic> _operationToMap(OpenApiOperation op) {
    final map = <String, dynamic>{'operationId': op.operationId};
    if (op.tags.isNotEmpty) map['tags'] = op.tags;
    if (op.summary != null) map['summary'] = op.summary;
    if (op.description != null) map['description'] = op.description;
    if (op.deprecated) map['deprecated'] = true;
    map.addAll(op.extensions);

    if (op.parameters.isNotEmpty) {
      map['parameters'] = op.parameters.map(_parameterToMap).toList();
    }

    if (op.requestBody != null) {
      map['requestBody'] = _requestBodyToMap(op.requestBody!);
    }

    final responsesMap = <String, dynamic>{};
    for (final entry in op.responses.entries) {
      responsesMap[entry.key] = _responseToMap(entry.value);
    }
    map['responses'] = responsesMap;

    return map;
  }

  Map<String, dynamic> _parameterToMap(OpenApiParameter p) {
    final inVal = switch (p.location) {
      ParameterLocation.path => 'path',
      ParameterLocation.query => 'query',
      ParameterLocation.header => 'header',
      ParameterLocation.cookie => 'cookie',
    };
    final map = <String, dynamic>{
      'name': p.name,
      'in': inVal,
      'required': p.required,
    };
    if (p.description != null) map['description'] = p.description;
    map['schema'] = _schemaNodeToMap(p.schema);
    return map;
  }

  Map<String, dynamic> _requestBodyToMap(OpenApiRequestBody body) {
    final map = <String, dynamic>{'required': body.required};
    if (body.description != null) map['description'] = body.description;
    final contentMap = <String, dynamic>{};
    for (final entry in body.content.entries) {
      contentMap[entry.key] = {'schema': _schemaNodeToMap(entry.value)};
    }
    map['content'] = contentMap;
    return map;
  }

  Map<String, dynamic> _responseToMap(OpenApiResponse resp) {
    final map = <String, dynamic>{'description': resp.description};
    if (resp.content != null && resp.content!.isNotEmpty) {
      final contentMap = <String, dynamic>{};
      for (final entry in resp.content!.entries) {
        contentMap[entry.key] = {'schema': _schemaNodeToMap(entry.value)};
      }
      map['content'] = contentMap;
    }
    return map;
  }

  dynamic _schemaNodeToMap(SchemaNode node) => switch (node) {
        SchemaRef ref => {r'$ref': ref.ref},
        SchemaObject obj => _schemaObjectToMap(obj),
      };

  Map<String, dynamic> _schemaObjectToMap(SchemaObject obj) {
    final map = <String, dynamic>{};
    if (obj.nullable == true) map['nullable'] = true;
    if (obj.description != null) map['description'] = obj.description;
    if (obj.defaultValue != null) map['default'] = obj.defaultValue;

    if (obj.enumValues != null && obj.enumValues!.isNotEmpty) {
      map['type'] = 'string';
      map['enum'] = obj.enumValues;
      return map;
    }

    if (obj.type != null) map['type'] = obj.type;
    if (obj.format != null) map['format'] = obj.format;
    if (obj.minimum != null) map['minimum'] = obj.minimum;
    if (obj.maximum != null) map['maximum'] = obj.maximum;
    if (obj.example != null) map['example'] = obj.example;

    if (obj.items != null) map['items'] = _schemaNodeToMap(obj.items!);

    if (obj.properties != null && obj.properties!.isNotEmpty) {
      final sortedKeys = obj.properties!.keys.toList()..sort();
      final propsMap = <String, dynamic>{};
      for (final key in sortedKeys) {
        propsMap[key] = _schemaNodeToMap(obj.properties![key]!);
      }
      map['properties'] = propsMap;
    }

    if (obj.required != null && obj.required!.isNotEmpty) {
      map['required'] = obj.required;
    }

    if (obj.additionalProperties != null) {
      map['additionalProperties'] = _schemaNodeToMap(obj.additionalProperties!);
    } else if (obj.additionalPropertiesAllowed == false) {
      map['additionalProperties'] = false;
    }

    if (obj.allOf != null && obj.allOf!.isNotEmpty) {
      map['allOf'] = obj.allOf!.map(_schemaNodeToMap).toList();
    }

    return map;
  }
}
