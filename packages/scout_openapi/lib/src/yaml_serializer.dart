// ignore_for_file: prefer_final_locals, no_leading_underscores_for_local_identifiers, prefer_adjacent_string_concatenation, curly_braces_in_flow_control_structures
import 'models/openapi_spec.dart';

class YamlSerializer {
  final _buf = StringBuffer();
  int _indent = 0;

  String serialize(OpenApiSpec spec) {
    _buf.clear();
    _indent = 0;

    _line('openapi: ${_q(spec.openapi)}');
    _writeInfo(spec.info);
    if (spec.servers.isNotEmpty) _writeServers(spec.servers);
    if (spec.tags.isNotEmpty) _writeTags(spec.tags);
    _writePaths(spec.paths);
    _writeComponents(spec.components);

    return _buf.toString();
  }

  void _writeInfo(OpenApiInfo info) {
    _line('info:');
    _indented(() {
      _line('title: ${_q(info.title)}');
      _line('version: ${_q(info.version)}');
      if (info.description != null)
        _line('description: ${_q(info.description!)}');
      if (info.contact != null) {
        _line('contact:');
        _indented(() {
          final c = info.contact!;
          if (c.name != null) _line('name: ${_q(c.name!)}');
          if (c.url != null) _line('url: ${_q(c.url!)}');
          if (c.email != null) _line('email: ${_q(c.email!)}');
        });
      }
    });
  }

  void _writeServers(List<OpenApiServer> servers) {
    _line('servers:');
    for (final s in servers) {
      _indented(() {
        _line('- url: ${_q(s.url)}');
        if (s.description != null) {
          _indented(() => _line('description: ${_q(s.description!)}'));
        }
      });
    }
  }

  void _writeTags(List<OpenApiTag> tags) {
    _line('tags:');
    for (final t in tags) {
      _indented(() {
        _line('- name: ${_q(t.name)}');
        if (t.description != null) {
          _indented(() => _line('description: ${_q(t.description!)}'));
        }
      });
    }
  }

  void _writePaths(Map<String, Map<String, OpenApiOperation>> paths) {
    _line('paths:');
    _indented(() {
      final sortedPaths = paths.keys.toList()..sort();
      for (final path in sortedPaths) {
        _line('${_q(path)}:');
        _indented(() {
          final methods = paths[path]!;
          const order = [
            'get',
            'post',
            'put',
            'patch',
            'delete',
            'head',
            'options'
          ];
          final sortedMethods = methods.keys.toList()
            ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
          for (final method in sortedMethods) {
            _writeOperation(method, methods[method]!);
          }
        });
      }
    });
  }

  void _writeOperation(String method, OpenApiOperation op) {
    _line('$method:');
    _indented(() {
      _line('operationId: ${_q(op.operationId)}');
      if (op.tags.isNotEmpty) {
        _line('tags:');
        _indented(() {
          for (final t in op.tags) _line('- ${_q(t)}');
        });
      }
      if (op.summary != null) _line('summary: ${_q(op.summary!)}');
      if (op.description != null) _line('description: ${_q(op.description!)}');
      if (op.deprecated) _line('deprecated: true');
      for (final entry in op.extensions.entries) {
        _line('${entry.key}: ${_serializeExtensionValue(entry.value)}');
      }

      if (op.parameters.isNotEmpty) {
        _line('parameters:');
        _indented(() {
          for (final p in op.parameters) _writeParameter(p);
        });
      }

      if (op.requestBody != null) _writeRequestBody(op.requestBody!);

      _line('responses:');
      _indented(() {
        for (final entry in op.responses.entries) {
          _writeResponse(entry.key, entry.value);
        }
      });
    });
  }

  void _writeParameter(OpenApiParameter param) {
    final inVal = switch (param.location) {
      ParameterLocation.path => 'path',
      ParameterLocation.query => 'query',
      ParameterLocation.header => 'header',
      ParameterLocation.cookie => 'cookie',
    };
    _line('- name: ${_q(param.name)}');
    _indented(() {
      _line('in: $inVal');
      _line('required: ${param.required}');
      if (param.description != null)
        _line('description: ${_q(param.description!)}');
      _line('schema:');
      _indented(() => _writeSchemaNode(param.schema));
    });
  }

  void _writeRequestBody(OpenApiRequestBody body) {
    _line('requestBody:');
    _indented(() {
      _line('required: ${body.required}');
      if (body.description != null)
        _line('description: ${_q(body.description!)}');
      _line('content:');
      _indented(() {
        for (final entry in body.content.entries) {
          _line('${entry.key}:');
          _indented(() {
            _line('schema:');
            _indented(() => _writeSchemaNode(entry.value));
          });
        }
      });
    });
  }

  void _writeResponse(String code, OpenApiResponse resp) {
    _line("'$code':");
    _indented(() {
      _line('description: ${_q(resp.description)}');
      if (resp.content != null && resp.content!.isNotEmpty) {
        _line('content:');
        _indented(() {
          for (final entry in resp.content!.entries) {
            _line('${entry.key}:');
            _indented(() {
              _line('schema:');
              _indented(() => _writeSchemaNode(entry.value));
            });
          }
        });
      }
    });
  }

  void _writeComponents(OpenApiComponents components) {
    if (components.schemas.isEmpty) return;
    _line('components:');
    _indented(() {
      _line('schemas:');
      _indented(() {
        final sortedNames = components.schemas.keys.toList()..sort();
        for (final name in sortedNames) {
          _line('$name:');
          _indented(() => _writeSchemaObject(components.schemas[name]!));
        }
      });
    });
  }

  void _writeSchemaNode(SchemaNode node) {
    switch (node) {
      case SchemaRef ref:
        _line(r'$ref: ' + _q(ref.ref));
      case SchemaObject obj:
        _writeSchemaObject(obj);
    }
  }

  void _writeSchemaObject(SchemaObject obj) {
    if (obj.nullable == true) _line('nullable: true');
    if (obj.description != null) _line('description: ${_q(obj.description!)}');
    if (obj.defaultValue != null) _line('default: ${_q(obj.defaultValue!)}');

    if (obj.enumValues != null && obj.enumValues!.isNotEmpty) {
      _line('type: string');
      _line('enum:');
      _indented(() {
        for (final v in obj.enumValues!) _line('- ${_q(v)}');
      });
      return;
    }

    if (obj.type != null) _line('type: ${obj.type}');
    if (obj.format != null) _line('format: ${obj.format}');
    if (obj.minimum != null) _line('minimum: ${obj.minimum}');
    if (obj.maximum != null) _line('maximum: ${obj.maximum}');
    if (obj.example != null) _line('example: ${_q(obj.example!)}');

    if (obj.items != null) {
      _line('items:');
      _indented(() => _writeSchemaNode(obj.items!));
    }

    if (obj.properties != null && obj.properties!.isNotEmpty) {
      _line('properties:');
      _indented(() {
        final sortedKeys = obj.properties!.keys.toList()..sort();
        for (final key in sortedKeys) {
          _line('${_q(key)}:');
          _indented(() => _writeSchemaNode(obj.properties![key]!));
        }
      });
    }

    if (obj.required != null && obj.required!.isNotEmpty) {
      _line('required:');
      _indented(() {
        for (final r in obj.required!) _line('- ${_q(r)}');
      });
    }

    if (obj.additionalProperties != null) {
      _line('additionalProperties:');
      _indented(() => _writeSchemaNode(obj.additionalProperties!));
    } else if (obj.additionalPropertiesAllowed == false) {
      _line('additionalProperties: false');
    }

    if (obj.allOf != null && obj.allOf!.isNotEmpty) {
      _line('allOf:');
      _indented(() {
        for (final s in obj.allOf!) {
          switch (s) {
            case SchemaRef ref:
              _line('- ' + r'$ref: ' + _q(ref.ref));
            case SchemaObject inner:
              _line('- type: ${inner.type ?? 'object'}');
          }
        }
      });
    }
  }

  String _serializeExtensionValue(dynamic value) {
    if (value is bool) return value.toString();
    if (value is num) return value.toString();
    if (value == null) return 'null';
    return _q(value.toString());
  }

  static final _quotingPattern = RegExp("[:\\[\\]{}&*!|>\"'%@`#,\\n]");

  String _q(String value) {
    if (_needsQuoting(value)) {
      final escaped = value.replaceAll("'", "''");
      return "'$escaped'";
    }
    return value;
  }

  bool _needsQuoting(String s) {
    if (s.isEmpty) return true;
    return s.contains(_quotingPattern) ||
        s.startsWith(RegExp(r'[\-?]')) ||
        s == 'true' ||
        s == 'false' ||
        s == 'null' ||
        double.tryParse(s) != null ||
        int.tryParse(s) != null;
  }

  void _line(String content) {
    _buf.writeln('${' ' * (_indent * 2)}$content');
  }

  void _indented(void Function() fn) {
    _indent++;
    fn();
    _indent--;
  }
}
