import 'package:analyzer/dart/element/type.dart';

class ExtractedEndpoint {
  final String fullPath;
  final String httpMethod;
  final String operationId;
  final String tag;
  final String? summary;
  final String? description;
  final bool deprecated;
  final bool internal;
  final List<ExtractedParam> parameters;
  final ExtractedBody? body;
  final DartType returnType;

  /// Custom HTTP responses declared via `@Endpoint(responses: {'201': 'Created'})`.
  /// Merged over the default response set in the builder.
  final Map<String, String> responses;

  const ExtractedEndpoint({
    required this.fullPath,
    required this.httpMethod,
    required this.operationId,
    required this.tag,
    this.summary,
    this.description,
    this.deprecated = false,
    this.internal = false,
    required this.parameters,
    this.body,
    required this.returnType,
    this.responses = const {},
  });
}

enum ParamKind { path, query }

class ExtractedParam {
  final String name;
  final ParamKind kind;
  final bool required;
  final String? description;
  final String primitiveType;
  final List<String>? enumValues;
  final num? minimum;
  final num? maximum;

  const ExtractedParam({
    required this.name,
    required this.kind,
    required this.required,
    this.description,
    this.primitiveType = 'string',
    this.enumValues,
    this.minimum,
    this.maximum,
  });
}

class ExtractedBodyField {
  final String name;
  final bool required;

  /// One of: string, integer, number, boolean, array, object
  final String type;

  /// Only set when [type] == 'array'. Defaults to 'string'.
  final String? arrayItemType;

  final List<String>? enumValues;

  /// True when a ':type' annotation was explicitly present in the DSL string.
  final bool typeSpecified;

  final num? minimum;
  final num? maximum;

  const ExtractedBodyField({
    required this.name,
    required this.required,
    this.type = 'string',
    this.arrayItemType,
    this.enumValues,
    this.typeSpecified = false,
    this.minimum,
    this.maximum,
  });
}

class ExtractedBody {
  final DartType? dartType;
  final List<ExtractedBodyField>? fields;

  /// Human-readable source location, e.g. "ClassName.methodName (lib/…/file.dart:42)".
  final String? source;

  const ExtractedBody({this.dartType, this.fields, this.source});
}
