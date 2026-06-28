import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:source_gen/source_gen.dart';

import 'annotations.dart';
import 'models/endpoint_info.dart';

const _apiServiceChecker = TypeChecker.fromRuntime(ApiService);
const _endpointChecker = TypeChecker.fromRuntime(Endpoint);
const _apiIgnoreChecker = TypeChecker.fromRuntime(ApiIgnore);

final _pathSegmentRe = RegExp(r'\{([^}:]+)(?::([^}]+))?\}');
final _numericRangeRe = RegExp(
    r'^(int(?:eger)?|num(?:ber)?|double|float)\((-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)\)$');

class EndpointExtractor {
  List<ExtractedEndpoint> extract(LibraryElement library) {
    final endpoints = <ExtractedEndpoint>[];

    for (final unit in library.units) {
      for (final classEl in unit.classes) {
        final serviceAnn = _apiServiceChecker.firstAnnotationOf(classEl);
        if (serviceAnn == null) continue;

        // @ApiIgnore on the class skips all its methods.
        if (_apiIgnoreChecker.hasAnnotationOf(classEl)) continue;

        final basePath = serviceAnn.getField('basePath')?.toStringValue() ?? '';
        final tag = serviceAnn.getField('tag')?.toStringValue() ?? classEl.name;

        for (final method in classEl.methods) {
          // @ApiIgnore on individual methods skips just that endpoint.
          if (_apiIgnoreChecker.hasAnnotationOf(method)) continue;

          final endpointAnn = _endpointChecker.firstAnnotationOf(method);
          if (endpointAnn == null) continue;
          final ep = _extractEndpoint(
              method: method, basePath: basePath, tag: tag, ann: endpointAnn);
          if (ep != null) endpoints.add(ep);
        }
      }
    }
    return endpoints;
  }

  ExtractedEndpoint? _extractEndpoint({
    required MethodElement method,
    required String basePath,
    required String tag,
    required dynamic ann,
  }) {
    final rawRelativePath = ann.getField('path')?.toStringValue() ?? '';
    final isAbsolutePath = ann.getField('absolutePath')?.toBoolValue() ?? false;

    final pathTypeHints = <String, String>{};
    final cleanRelativePath =
        rawRelativePath.replaceAllMapped(_pathSegmentRe, (m) {
      final name = m.group(1)!;
      final hint = m.group(2);
      if (hint != null) pathTypeHints[name] = hint;
      return '{$name}';
    });

    final fullPath = isAbsolutePath
        ? (cleanRelativePath.startsWith('/')
            ? cleanRelativePath
            : '/$cleanRelativePath')
        : _joinPaths(basePath, cleanRelativePath);
    final httpMethod = _resolveHttpMethod(ann);

    final operationIdOverride = ann.getField('operationId')?.toStringValue();
    final operationId = (operationIdOverride?.isNotEmpty ?? false)
        ? operationIdOverride!
        : '${_lowerFirst(_classNameOf(method))}_${method.name}';

    final pathParams = _pathSegmentRe.allMatches(fullPath).map((m) {
      final name = m.group(1)!;
      final hint = pathTypeHints[name];
      return hint != null
          ? _parseParamDsl('$name:$hint', ParamKind.path, forceRequired: true)
          : ExtractedParam(name: name, kind: ParamKind.path, required: true);
    }).toList();

    final List<DartObject> rawQueryParams =
        ann.getField('queryParams')?.toListValue() ?? [];
    final queryParams = rawQueryParams
        .map((v) => v.toStringValue() ?? '')
        .where((s) => s.isNotEmpty)
        .map((s) => _parseParamDsl(s, ParamKind.query))
        .toList();

    final bodyTypeDart = ann.getField('bodyType')?.toTypeValue();
    final List<DartObject> rawBodyFields =
        ann.getField('body')?.toListValue() ?? [];
    final bodyFields = rawBodyFields
        .map((v) => v.toStringValue() ?? '')
        .where((s) => s.isNotEmpty)
        .map(_parseBodyFieldDsl)
        .toList();

    ExtractedBody? body;
    if (bodyTypeDart != null || bodyFields.isNotEmpty) {
      final source = _methodSource(method);
      if (bodyTypeDart != null) {
        body = ExtractedBody(
            dartType: bodyTypeDart,
            fields: bodyFields.isNotEmpty ? bodyFields : null,
            source: source);
      } else {
        body = ExtractedBody(fields: bodyFields, source: source);
      }
    }

    final rawResponses = ann.getField('responses')?.toMapValue() ?? {};
    final customResponses = <String, String>{};
    for (final entry in rawResponses.entries) {
      final code = entry.key?.toStringValue();
      final desc = entry.value?.toStringValue();
      if (code != null && desc != null) customResponses[code] = desc;
    }

    return ExtractedEndpoint(
      fullPath: fullPath,
      httpMethod: httpMethod,
      operationId: operationId,
      tag: tag,
      summary: ann.getField('summary')?.toStringValue(),
      description: ann.getField('description')?.toStringValue(),
      deprecated: ann.getField('deprecated')?.toBoolValue() ?? false,
      internal: ann.getField('internal')?.toBoolValue() ?? false,
      parameters: [...pathParams, ...queryParams],
      body: body,
      returnType: _unwrapFuture(method.returnType),
      responses: customResponses,
    );
  }

  String _joinPaths(String base, String relative) {
    final b = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final r = relative.startsWith('/') ? relative : '/$relative';
    final joined = '$b$r';
    return joined.length > 1 && joined.endsWith('/')
        ? joined.substring(0, joined.length - 1)
        : joined;
  }

  String _resolveHttpMethod(dynamic ann) {
    final enumField = ann.getField('method');
    if (enumField == null) return 'get';
    final varName = enumField.variable?.name;
    if (varName != null) return varName.toLowerCase();
    return enumField.getField('_name')?.toStringValue()?.toLowerCase() ??
        enumField.getField('name')?.toStringValue()?.toLowerCase() ??
        'get';
  }

  String _classNameOf(MethodElement method) =>
      (method.enclosingElement as ClassElement?)?.name ?? 'Unknown';

  String _methodSource(MethodElement method) {
    final className = _classNameOf(method);
    final label = '$className.${method.name}';
    final uri = method.source.uri;
    final String filePath;
    if (uri.scheme == 'package') {
      filePath = uri.toString();
    } else {
      final path = uri.path;
      final libIdx = path.lastIndexOf('/lib/');
      filePath = libIdx != -1 ? path.substring(libIdx + 1) : path;
    }
    int? line;
    final enclosing = method.enclosingElement;
    if (enclosing is ClassElement) {
      final unit = enclosing.enclosingElement;
      line = unit.lineInfo.getLocation(method.nameOffset).lineNumber;
    }
    final location = line != null ? '$filePath:$line' : filePath;
    return '$label ($location)';
  }

  String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  DartType _unwrapFuture(DartType type) {
    if (type is InterfaceType &&
        type.element.name == 'Future' &&
        type.typeArguments.isNotEmpty) {
      return _unwrapFuture(type.typeArguments.first);
    }
    return type;
  }
}

ExtractedParam _parseParamDsl(String raw, ParamKind kind,
    {bool forceRequired = false}) {
  final s = raw.trim();
  final colonIdx = s.indexOf(':');
  final nameSection = colonIdx == -1 ? s : s.substring(0, colonIdx);
  final required = forceRequired || !nameSection.contains('?');
  final name = nameSection.replaceAll('?', '').trim();

  String primitiveType = 'string';
  List<String>? enumValues;
  num? minimum;
  num? maximum;

  if (colonIdx != -1) {
    final typePart = s.substring(colonIdx + 1).trim();
    if (typePart.startsWith('enum[') && typePart.endsWith(']')) {
      final inner = typePart.substring(5, typePart.length - 1);
      final values = inner
          .split(',')
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)
          .toList();
      if (values.isNotEmpty) enumValues = values;
    } else {
      final rangeMatch = _numericRangeRe.firstMatch(typePart);
      if (rangeMatch != null) {
        primitiveType = _normalizeScalarType(rangeMatch.group(1)!);
        final minStr = rangeMatch.group(2)!;
        final maxStr = rangeMatch.group(3)!;
        minimum = minStr.isNotEmpty ? num.tryParse(minStr) : null;
        maximum = maxStr.isNotEmpty ? num.tryParse(maxStr) : null;
      } else {
        primitiveType = _normalizeScalarType(typePart);
      }
    }
  }

  return ExtractedParam(
    name: name,
    kind: kind,
    required: required,
    primitiveType: primitiveType,
    enumValues: enumValues,
    minimum: minimum,
    maximum: maximum,
  );
}

ExtractedBodyField _parseBodyFieldDsl(String raw) {
  final s = raw.trim();
  final colonIdx = s.indexOf(':');
  final nameSection = colonIdx == -1 ? s : s.substring(0, colonIdx);
  final required = !nameSection.contains('?');
  final name = nameSection.replaceAll('?', '').trim();

  if (colonIdx == -1) {
    return ExtractedBodyField(name: name, required: required);
  }

  final typePart = s.substring(colonIdx + 1).trim();

  if (typePart.startsWith('enum[') && typePart.endsWith(']')) {
    final inner = typePart.substring(5, typePart.length - 1);
    final enumValues = inner
        .split(',')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList();
    if (enumValues.isNotEmpty) {
      return ExtractedBodyField(
          name: name,
          required: required,
          type: 'string',
          enumValues: enumValues,
          typeSpecified: true);
    }
  }

  if (typePart.startsWith('array[') && typePart.endsWith(']')) {
    final itemTypeRaw = typePart.substring(6, typePart.length - 1).trim();
    return ExtractedBodyField(
        name: name,
        required: required,
        type: 'array',
        arrayItemType: _normalizeScalarType(itemTypeRaw),
        typeSpecified: true);
  }

  if (typePart == 'array') {
    return ExtractedBodyField(
        name: name,
        required: required,
        type: 'array',
        arrayItemType: 'string',
        typeSpecified: true);
  }

  if (typePart == 'object') {
    return ExtractedBodyField(
        name: name, required: required, type: 'object', typeSpecified: true);
  }

  final rangeMatch = _numericRangeRe.firstMatch(typePart);
  if (rangeMatch != null) {
    final type = _normalizeScalarType(rangeMatch.group(1)!);
    final minStr = rangeMatch.group(2)!;
    final maxStr = rangeMatch.group(3)!;
    final minimum = minStr.isNotEmpty ? num.tryParse(minStr) : null;
    final maximum = maxStr.isNotEmpty ? num.tryParse(maxStr) : null;
    return ExtractedBodyField(
        name: name,
        required: required,
        type: type,
        minimum: minimum,
        maximum: maximum,
        typeSpecified: true);
  }

  return ExtractedBodyField(
      name: name,
      required: required,
      type: _normalizeScalarType(typePart),
      typeSpecified: true);
}

String _normalizeScalarType(String raw) {
  switch (raw.toLowerCase()) {
    case 'int':
    case 'integer':
      return 'integer';
    case 'double':
    case 'float':
    case 'number':
      return 'number';
    case 'bool':
    case 'boolean':
      return 'boolean';
    default:
      return 'string';
  }
}
