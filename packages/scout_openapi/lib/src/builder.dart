// ignore_for_file: prefer_final_locals, no_leading_underscores_for_local_identifiers, prefer_adjacent_string_concatenation, curly_braces_in_flow_control_structures
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:glob/glob.dart';
import 'package:source_gen/source_gen.dart';

import 'annotations.dart';
import 'endpoint_extractor.dart';
import 'fromjson_key_extractor.dart';
import 'json_serializer.dart';
import 'schema_builder.dart';
import 'yaml_serializer.dart';
import 'models/endpoint_info.dart';
import 'models/openapi_spec.dart';

Builder openApiBuilder(BuilderOptions options) =>
    OpenApiBuilder(options.config);

class OpenApiBuilder implements Builder {
  final Map<String, dynamic> _options;

  OpenApiBuilder(this._options);

  @override
  Map<String, List<String>> get buildExtensions {
    return {
      r'$package$': [_outputPath]
    };
  }

  String get _outputPath {
    if (_options.containsKey('output_path')) {
      return _options['output_path'] as String;
    }
    return _outputFormat == 'json' ? 'api_spec.json' : 'api_spec.yaml';
  }

  String get _outputFormat =>
      (_options['output_format'] as String? ?? 'yaml').toLowerCase();

  @override
  Future<void> build(BuildStep buildStep) async {
    final title = _options['title'] as String? ?? 'API Specification';
    final version = _options['version'] as String? ?? '1.0.0';
    final description = _options['description'] as String?;
    final baseUrl =
        _options['base_url'] as String? ?? 'https://api.example.com';
    final scanPath = _options['scan_path'] as String? ?? 'lib/**/*.dart';
    final modelScanPath =
        _options['model_scan_path'] as String? ?? 'lib/**/*.dart';
    final excludeInternal = _options['exclude_internal'] as bool? ?? false;
    final allowUnresolvedOverrides =
        _options['allow_unresolved_overrides'] as bool? ?? false;

    final contactRaw = _options['contact'] as Map?;
    final contact = contactRaw == null
        ? null
        : OpenApiContact(
            name: contactRaw['name'] as String?,
            url: contactRaw['url'] as String?,
            email: contactRaw['email'] as String?,
          );

    final endpointExtractor = EndpointExtractor();
    final keyExtractor = FromJsonKeyExtractor();
    final allEndpoints = <ExtractedEndpoint>[];
    final tagSet = <String, String?>{};

    await for (final inputId in buildStep.findAssets(Glob(modelScanPath))) {
      if (!inputId.path.endsWith('.dart')) continue;
      if (inputId.path.contains('.g.dart') ||
          inputId.path.contains('.freezed.dart')) continue;
      try {
        if (!await buildStep.resolver.isLibrary(inputId)) continue;
        final library = await buildStep.resolver.libraryFor(inputId);
        await keyExtractor.extractFromLibrary(library, buildStep);
      } catch (e) {
        log.fine(
            '[scout_openapi] Skipped ${inputId.path} during key extraction: $e');
      }
    }

    await for (final inputId in buildStep.findAssets(Glob(scanPath))) {
      if (!inputId.path.endsWith('.dart')) continue;
      if (inputId.path.contains('.g.dart') ||
          inputId.path.contains('.freezed.dart')) continue;

      LibraryElement library;
      try {
        if (!await buildStep.resolver.isLibrary(inputId)) continue;
        library = await buildStep.resolver.libraryFor(inputId);
      } catch (_) {
        continue;
      }

      _collectTags(library, tagSet);
      allEndpoints.addAll(endpointExtractor.extract(library));
    }

    if (allEndpoints.isEmpty) {
      log.warning(
          '[scout_openapi] No @ApiService classes found under "$scanPath". Skipping.');
      return;
    }

    final visibleEndpoints = excludeInternal
        ? allEndpoints.where((e) => !e.internal).toList()
        : allEndpoints;

    if (excludeInternal && visibleEndpoints.length < allEndpoints.length) {
      log.info(
          '[scout_openapi] Excluded ${allEndpoints.length - visibleEndpoints.length} internal endpoint(s).');
    }

    final schemaBuilder = SchemaBuilder(
      jsonKeyOverrides: keyExtractor.mappingsForClassKey,
      toJsonKeyOverrides: keyExtractor.toJsonMappingsForClassKey,
    );

    final paths = <String, Map<String, OpenApiOperation>>{};
    for (final ep in visibleEndpoints) {
      paths.putIfAbsent(ep.fullPath, () => {})[ep.httpMethod] =
          _buildOperation(ep, schemaBuilder);
    }

    if (schemaBuilder.unresolvedOverrides.isNotEmpty) {
      final list =
          schemaBuilder.unresolvedOverrides.map((s) => '  - $s').join('\n');
      final message =
          '[scout_openapi] ${schemaBuilder.unresolvedOverrides.length} body override(s) '
          'reference field(s) that do not exist on the target schema:\n$list\n'
          'Use the Dart field name (not the JSON key). This usually means a field '
          'was renamed but the @Endpoint(body: [...]) override was not updated.\n'
          'Set "allow_unresolved_overrides: true" in build.yaml to downgrade this to a warning.';
      if (allowUnresolvedOverrides) {
        log.warning(message);
      } else {
        throw StateError(message);
      }
    }

    final tags = tagSet.entries
        .map((e) => OpenApiTag(name: e.key, description: e.value))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final spec = OpenApiSpec(
      info: OpenApiInfo(
          title: title,
          version: version,
          description: description,
          contact: contact),
      servers: [OpenApiServer(url: baseUrl, description: 'Default server')],
      tags: tags,
      paths: paths,
      components: OpenApiComponents(schemas: schemaBuilder.components),
    );

    final output = _outputFormat == 'json'
        ? JsonSerializer().serialize(spec)
        : YamlSerializer().serialize(spec);

    await buildStep.writeAsString(
      AssetId(buildStep.inputId.package, _outputPath),
      output,
    );

    log.info(
      '[scout_openapi] Generated $_outputPath — '
      '${allEndpoints.length} endpoint(s), ${schemaBuilder.components.length} schema(s).',
    );
  }

  static const _apiServiceChecker = TypeChecker.fromRuntime(ApiService);

  void _collectTags(LibraryElement library, Map<String, String?> tagSet) {
    for (final unit in library.units) {
      for (final classEl in unit.classes) {
        final ann = _apiServiceChecker.firstAnnotationOf(classEl);
        if (ann == null) continue;
        final tag = ann.getField('tag')?.toStringValue() ?? classEl.name;
        final desc = ann.getField('tagDescription')?.toStringValue();
        tagSet.putIfAbsent(tag, () => desc);
      }
    }
  }

  OpenApiOperation _buildOperation(
      ExtractedEndpoint ep, SchemaBuilder schemaBuilder) {
    final parameters = ep.parameters.map((p) {
      final schema = (p.enumValues != null && p.enumValues!.isNotEmpty)
          ? SchemaObject(type: 'string', enumValues: p.enumValues)
          : SchemaObject(
              type: p.primitiveType, minimum: p.minimum, maximum: p.maximum);
      return OpenApiParameter(
        name: p.name,
        location: p.kind == ParamKind.path
            ? ParameterLocation.path
            : ParameterLocation.query,
        required: p.required,
        description: p.description,
        schema: schema,
      );
    }).toList();

    const _noBodyMethods = {'get', 'head', 'delete'};
    OpenApiRequestBody? requestBody;
    if (ep.body != null && !_noBodyMethods.contains(ep.httpMethod)) {
      final SchemaNode bodySchema;
      if (ep.body!.dartType != null) {
        final overrides = ep.body!.fields;
        bodySchema = (overrides != null && overrides.isNotEmpty)
            ? schemaBuilder.resolveRequestWithOverrides(
                ep.body!.dartType!, overrides,
                source: ep.body!.source)
            : schemaBuilder.resolveRequest(ep.body!.dartType!);
      } else {
        bodySchema = _buildInlineBodySchema(ep.body!.fields!);
      }
      requestBody =
          OpenApiRequestBody(content: {'application/json': bodySchema});
    }

    final responseSchema = schemaBuilder.resolve(ep.returnType);

    // Default responses; overridden per-key by anything in ep.responses.
    final defaultResponses = <String, OpenApiResponse>{
      '200': OpenApiResponse(
          description: 'Successful response',
          content: {'application/json': responseSchema}),
      '400': const OpenApiResponse(description: 'Bad request'),
      '401': const OpenApiResponse(description: 'Unauthorized'),
      '500': const OpenApiResponse(description: 'Internal server error'),
    };
    if (ep.responses.isNotEmpty) {
      for (final entry in ep.responses.entries) {
        defaultResponses[entry.key] = OpenApiResponse(description: entry.value);
      }
    }

    return OpenApiOperation(
      operationId: ep.operationId,
      tags: [ep.tag],
      summary: ep.summary,
      description: ep.description,
      deprecated: ep.deprecated,
      parameters: parameters,
      requestBody: requestBody,
      extensions: ep.internal ? const {'x-internal': true} : const {},
      responses: defaultResponses,
    );
  }

  SchemaNode _fieldSchema(ExtractedBodyField f) {
    if (f.enumValues != null && f.enumValues!.isNotEmpty) {
      return SchemaObject(type: 'string', enumValues: f.enumValues);
    }
    if (f.type == 'array') {
      return SchemaObject(
          type: 'array',
          items: SchemaObject(type: f.arrayItemType ?? 'string'));
    }
    return SchemaObject(type: f.type, minimum: f.minimum, maximum: f.maximum);
  }

  SchemaObject _buildInlineBodySchema(List<ExtractedBodyField> fields) {
    final props = <String, SchemaNode>{};
    final required = <String>[];
    final nestedGroups = <String, List<ExtractedBodyField>>{};

    for (final f in fields) {
      final dotIdx = f.name.indexOf('.');
      if (dotIdx == -1) {
        props[f.name] = _fieldSchema(f);
        if (f.required) required.add(f.name);
      } else {
        final parent = f.name.substring(0, dotIdx);
        final child = f.name.substring(dotIdx + 1);
        nestedGroups.putIfAbsent(parent, () => []).add(ExtractedBodyField(
              name: child,
              required: f.required,
              type: f.type,
              arrayItemType: f.arrayItemType,
              enumValues: f.enumValues,
              typeSpecified: f.typeSpecified,
              minimum: f.minimum,
              maximum: f.maximum,
            ));
      }
    }

    for (final entry in nestedGroups.entries) {
      props[entry.key] = _buildInlineBodySchema(entry.value);
      if (entry.value.any((f) => f.required)) required.add(entry.key);
    }

    return SchemaObject(
      type: 'object',
      properties: props.isEmpty ? null : props,
      required: required.isEmpty ? null : required,
    );
  }
}
