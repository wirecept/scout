// ignore_for_file: prefer_final_locals, no_leading_underscores_for_local_identifiers, prefer_adjacent_string_concatenation, curly_braces_in_flow_control_structures
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart' show log;
import 'package:source_gen/source_gen.dart';

import 'models/endpoint_info.dart';
import 'models/openapi_spec.dart';

const _jsonKeyChecker =
    TypeChecker.fromUrl('package:json_annotation/src/json_key.dart#JsonKey');

class SchemaBuilder {
  final Map<String, String> Function(String classKey) jsonKeyOverrides;

  /// When set, [resolveRequest] uses these mappings (fieldName → JSON key from toJson)
  /// instead of [jsonKeyOverrides] when building request-body schemas.
  final Map<String, String> Function(String classKey)? toJsonKeyOverrides;

  final Map<String, SchemaObject> components = {};
  final Map<String, String> _elementToSchemaName = {};
  final Map<String, String> _elementToRequestSchemaName = {};
  final Set<String> _inProgress = {};
  final Set<String> _inProgressRequest = {};

  /// Per-schema index: schemaName → { dartFieldName → jsonKey }.
  /// Populated whenever a field's JSON key differs from its Dart field name.
  /// Used by [_findPropertyKey] so overrides work by Dart name without any
  /// compound string encoding in property map keys.
  final Map<String, Map<String, String>> _dartFieldNames = {};

  /// Body-override targets that did not resolve to any field on the schema.
  /// The builder turns a non-empty list into a hard build failure unless the
  /// caller opted out — this is how field-rename drift is caught at PR time
  /// rather than silently emitting a stale spec.
  final List<String> unresolvedOverrides = [];

  SchemaBuilder({
    Map<String, String> Function(String)? jsonKeyOverrides,
    this.toJsonKeyOverrides,
  }) : jsonKeyOverrides = jsonKeyOverrides ?? ((_) => const {});

  String _uniqueSchemaName(String baseName) {
    if (!components.containsKey(baseName)) return baseName;
    var counter = 2;
    while (components.containsKey('$baseName$counter')) {
      counter++;
    }
    return '$baseName$counter';
  }

  SchemaNode resolve(DartType type) {
    final nullable = type.nullabilitySuffix == NullabilitySuffix.question;
    final node = _resolveBase(type);
    if (!nullable) return node;

    return switch (node) {
      SchemaRef ref => SchemaObject(nullable: true, allOf: [ref]),
      SchemaObject obj => obj.copyWith(nullable: true),
    };
  }

  SchemaNode _resolveBase(DartType type) {
    if (type is InterfaceType) return _resolveInterface(type);
    if (type is DynamicType) return const SchemaObject(type: 'object');
    if (type is VoidType) return const SchemaObject(type: 'object');
    return const SchemaObject(type: 'object');
  }

  SchemaNode _resolveInterface(InterfaceType type) {
    final name = type.element.name;

    switch (name) {
      case 'String':
        return const SchemaObject(type: 'string');
      case 'int':
        return const SchemaObject(type: 'integer', format: 'int64');
      case 'double':
        return const SchemaObject(type: 'number', format: 'double');
      case 'num':
        return const SchemaObject(type: 'number');
      case 'bool':
        return const SchemaObject(type: 'boolean');
      case 'dynamic':
      case 'Object':
        return const SchemaObject(type: 'object');
    }

    if (name == 'Future' && type.typeArguments.isNotEmpty) {
      return resolve(type.typeArguments.first);
    }

    if (name == 'List' && type.typeArguments.isNotEmpty) {
      return SchemaObject(
          type: 'array', items: resolve(type.typeArguments.first));
    }

    if (name == 'Map' && type.typeArguments.length == 2) {
      return SchemaObject(
          type: 'object', additionalProperties: resolve(type.typeArguments[1]));
    }

    if (type.element is EnumElement) {
      return _buildEnum(type.element as EnumElement);
    }

    if (type.element is ClassElement) {
      return _buildClass(type);
    }

    return const SchemaObject(type: 'object');
  }

  SchemaNode _buildEnum(EnumElement element) {
    final elementId = '${element.library.identifier}#${element.name}';
    if (_elementToSchemaName.containsKey(elementId)) {
      return SchemaRef(
          '#/components/schemas/${_elementToSchemaName[elementId]}');
    }

    final schemaName = _uniqueSchemaName(element.name);
    _elementToSchemaName[elementId] = schemaName;

    final values = element.fields
        .where((f) => f.isEnumConstant)
        .map((f) => f.name)
        .toList();
    components[schemaName] = SchemaObject(type: 'string', enumValues: values);
    return SchemaRef('#/components/schemas/$schemaName');
  }

  SchemaNode _buildClass(InterfaceType type) {
    final element = type.element as ClassElement;
    // Base key is library#ClassName WITHOUT type args — this is what the
    // fromJson/toJson key maps are keyed by, so JSON-key resolution must use it.
    final classKey = '${element.library.identifier}#${element.name}';
    final generic = _isGenericInstantiation(type);
    // Cache/identity key DOES include type args so PageResponse<Pet> and
    // PageResponse<Order> are distinct schemas instead of colliding.
    final cacheId = generic ? _genericElementId(type) : classKey;

    if (_elementToSchemaName.containsKey(cacheId)) {
      return SchemaRef('#/components/schemas/${_elementToSchemaName[cacheId]}');
    }
    if (_inProgress.contains(cacheId)) {
      return SchemaRef(
          '#/components/schemas/${_elementToSchemaName[cacheId]!}');
    }

    final schemaName =
        _uniqueSchemaName(generic ? _genericSchemaName(type) : element.name);
    _elementToSchemaName[cacheId] = schemaName;
    _inProgress.add(cacheId);

    final properties = <String, SchemaNode>{};
    final requiredFields = <String>[];

    for (final field in _collectFields(element)) {
      if (field.isStatic || field.isSynthetic || field.name.startsWith('_'))
        continue;

      final jsonKey = _resolveFieldJsonKey(field, classKey);
      // Always store by JSON key. Track dart name in side-index when they differ.
      if (jsonKey != field.name) {
        _dartFieldNames.putIfAbsent(schemaName, () => {})[field.name] = jsonKey;
      }

      // Substitute type parameters for the actual type arguments so a field
      // declared `final T data` resolves against the concrete payload type.
      final fieldType = _substitutedFieldType(type, field, generic);
      final isRequired =
          fieldType.nullabilitySuffix != NullabilitySuffix.question;
      final enumDefault = isRequired ? _requiredEnumDefault(fieldType) : null;
      final resolvedSchema = resolve(fieldType);
      properties[jsonKey] = switch ((resolvedSchema, enumDefault)) {
        (_, null) => resolvedSchema,
        (SchemaObject obj, String defaultValue) =>
          obj.copyWith(defaultValue: defaultValue),
        (SchemaRef ref, String defaultValue) =>
          SchemaObject(defaultValue: defaultValue, allOf: [ref]),
      };

      if (isRequired) requiredFields.add(jsonKey);
    }

    components[schemaName] = SchemaObject(
      type: 'object',
      properties: properties.isEmpty ? null : properties,
      required: requiredFields.isEmpty ? null : requiredFields,
    );
    _inProgress.remove(cacheId);
    return SchemaRef('#/components/schemas/$schemaName');
  }

  /// True when [type] is a class instantiated with concrete type arguments
  /// (e.g. `PageResponse<Pet>`), i.e. a generic wrapper/envelope.
  bool _isGenericInstantiation(InterfaceType type) =>
      type.typeArguments.isNotEmpty && type.element.typeParameters.isNotEmpty;

  /// Resolves a field's type with generic substitution applied. For a generic
  /// instantiation we read the field's getter return type off the *instantiated*
  /// [InterfaceType], which analyzer returns already substituted (and follows
  /// the inheritance chain). Falls back to the declared type if unavailable.
  DartType _substitutedFieldType(
      InterfaceType type, FieldElement field, bool generic) {
    if (!generic) return field.type;
    return type.getGetter(field.name)?.returnType ?? field.type;
  }

  /// Identity key including type arguments, e.g.
  /// `package:x/y.dart#PageResponse<package:x/m.dart#Pet>`.
  String _genericElementId(InterfaceType type) {
    final base = '${type.element.library.identifier}#${type.element.name}';
    final args = type.typeArguments
        .map((t) => t.getDisplayString(withNullability: false))
        .join(',');
    return '$base<$args>';
  }

  /// PascalCase schema name for a generic instantiation: `PageResponse<Pet>`
  /// becomes `PageResponsePet`, `Result<User, ApiError>` → `ResultUserApiError`.
  String _genericSchemaName(InterfaceType type) =>
      '${type.element.name}${type.typeArguments.map(_typeArgSuffix).join()}';

  String _typeArgSuffix(DartType t) {
    if (t is InterfaceType) {
      final inner = t.typeArguments.map(_typeArgSuffix).join();
      return '${t.element.name}$inner';
    }
    // Strip anything non-alphanumeric (nullability markers, etc.).
    return t
        .getDisplayString(withNullability: false)
        .replaceAll(RegExp('[^A-Za-z0-9]'), '');
  }

  List<FieldElement> _collectFields(ClassElement element) {
    final seen = <String>{};
    final result = <FieldElement>[];
    ClassElement? cursor = element;
    while (cursor != null && cursor.name != 'Object') {
      for (final f in cursor.fields) {
        if (!seen.contains(f.name)) {
          seen.add(f.name);
          result.add(f);
        }
      }
      cursor = cursor.supertype?.element as ClassElement?;
    }
    return result;
  }

  String _resolveFieldJsonKey(FieldElement field, String classKey) {
    // 1. Explicit override from fromJson AST extraction.
    final fromJsonKey = jsonKeyOverrides(classKey)[field.name];
    if (fromJsonKey != null && fromJsonKey.isNotEmpty) return fromJsonKey;

    // 2. @JsonKey(name: ...) on the class field itself (json_serializable pattern).
    try {
      final jsonKeyAnn = _jsonKeyChecker.firstAnnotationOf(field);
      final name = jsonKeyAnn?.getField('name')?.toStringValue();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}

    // 3. @JsonKey(name: ...) on a constructor parameter with the same Dart name.
    //    Covers Freezed factory constructors and json_serializable constructor params.
    try {
      final enclosing = field.enclosingElement;
      if (enclosing is! ClassElement) return field.name;
      for (final ctor in enclosing.constructors) {
        for (final param in ctor.parameters) {
          if (param.name == field.name) {
            final jsonKeyAnn = _jsonKeyChecker.firstAnnotationOf(param);
            final name = jsonKeyAnn?.getField('name')?.toStringValue();
            if (name != null && name.isNotEmpty) return name;
          }
        }
      }
    } catch (_) {}

    return field.name;
  }

  String? _requiredEnumDefault(DartType type) {
    if (type is! InterfaceType) return null;
    final element = type.element;
    if (element is! EnumElement) return null;
    for (final field in element.fields) {
      if (field.isEnumConstant) return field.name;
    }
    return null;
  }

  SchemaNode resolveRequest(DartType type) {
    if (toJsonKeyOverrides == null) return resolve(type);
    final nullable = type.nullabilitySuffix == NullabilitySuffix.question;
    final node = _resolveBaseRequest(type);
    if (!nullable) return node;
    return switch (node) {
      SchemaRef ref => SchemaObject(nullable: true, allOf: [ref]),
      SchemaObject obj => obj.copyWith(nullable: true),
    };
  }

  SchemaNode resolveRequestWithOverrides(
      DartType type, List<ExtractedBodyField> overrides,
      {String? source}) {
    if (toJsonKeyOverrides == null)
      return resolveWithOverrides(type, overrides, source: source);
    final baseNode = resolveRequest(type);
    if (overrides.isEmpty) return baseNode;
    if (baseNode is! SchemaRef) return baseNode;
    final baseName = _schemaNameFromRef(baseNode.ref);
    final baseSchema = components[baseName];
    if (baseSchema == null) return baseNode;
    return _applyFieldOverrides(baseName, baseSchema, overrides,
        source: source);
  }

  SchemaNode _resolveBaseRequest(DartType type) {
    if (type is InterfaceType) return _resolveInterfaceRequest(type);
    if (type is DynamicType) return const SchemaObject(type: 'object');
    if (type is VoidType) return const SchemaObject(type: 'object');
    return const SchemaObject(type: 'object');
  }

  SchemaNode _resolveInterfaceRequest(InterfaceType type) {
    final name = type.element.name;
    switch (name) {
      case 'String':
        return const SchemaObject(type: 'string');
      case 'int':
        return const SchemaObject(type: 'integer', format: 'int64');
      case 'double':
        return const SchemaObject(type: 'number', format: 'double');
      case 'num':
        return const SchemaObject(type: 'number');
      case 'bool':
        return const SchemaObject(type: 'boolean');
      case 'dynamic':
      case 'Object':
        return const SchemaObject(type: 'object');
    }
    if (name == 'Future' && type.typeArguments.isNotEmpty) {
      return resolveRequest(type.typeArguments.first);
    }
    if (name == 'List' && type.typeArguments.isNotEmpty) {
      return SchemaObject(
          type: 'array', items: resolveRequest(type.typeArguments.first));
    }
    if (name == 'Map' && type.typeArguments.length == 2) {
      return SchemaObject(
          type: 'object',
          additionalProperties: resolveRequest(type.typeArguments[1]));
    }
    if (type.element is EnumElement)
      return _buildEnum(type.element as EnumElement);
    if (type.element is ClassElement) return _buildClassRequest(type);
    return const SchemaObject(type: 'object');
  }

  bool _needsRequestSchema(ClassElement element, String classKey) {
    final toJsonKeys = toJsonKeyOverrides!(classKey);
    for (final field in _collectFields(element)) {
      if (field.isStatic || field.isSynthetic || field.name.startsWith('_'))
        continue;
      final requestKey = toJsonKeys[field.name] ?? field.name;
      final responseKey = _resolveFieldJsonKey(field, classKey);
      if (requestKey != responseKey) return true;
    }
    return false;
  }

  SchemaNode _buildClassRequest(InterfaceType type) {
    final element = type.element as ClassElement;
    final classKey = '${element.library.identifier}#${element.name}';
    final generic = _isGenericInstantiation(type);
    final cacheId = generic ? _genericElementId(type) : classKey;

    if (_elementToRequestSchemaName.containsKey(cacheId)) {
      return SchemaRef(
          '#/components/schemas/${_elementToRequestSchemaName[cacheId]}');
    }
    if (_inProgressRequest.contains(cacheId)) {
      return SchemaRef(
          '#/components/schemas/${_elementToRequestSchemaName[cacheId]!}');
    }

    if (!_needsRequestSchema(element, classKey)) {
      _buildClass(type);
      _elementToRequestSchemaName[cacheId] = _elementToSchemaName[cacheId]!;
      return SchemaRef(
          '#/components/schemas/${_elementToSchemaName[cacheId]!}');
    }

    final schemaName = _uniqueSchemaName(generic
        ? '${_genericSchemaName(type)}Request'
        : '${element.name}Request');
    _elementToRequestSchemaName[cacheId] = schemaName;
    _inProgressRequest.add(cacheId);

    final properties = <String, SchemaNode>{};
    final requiredFields = <String>[];

    for (final field in _collectFields(element)) {
      if (field.isStatic || field.isSynthetic || field.name.startsWith('_'))
        continue;

      final jsonKey = _resolveFieldJsonKeyForRequest(field, classKey);
      if (jsonKey != field.name) {
        _dartFieldNames.putIfAbsent(schemaName, () => {})[field.name] = jsonKey;
      }

      final fieldType = _substitutedFieldType(type, field, generic);
      final isRequired =
          fieldType.nullabilitySuffix != NullabilitySuffix.question;
      final enumDefault = isRequired ? _requiredEnumDefault(fieldType) : null;
      final resolvedSchema = resolveRequest(fieldType);
      properties[jsonKey] = switch ((resolvedSchema, enumDefault)) {
        (_, null) => resolvedSchema,
        (SchemaObject obj, String defaultValue) =>
          obj.copyWith(defaultValue: defaultValue),
        (SchemaRef ref, String defaultValue) =>
          SchemaObject(defaultValue: defaultValue, allOf: [ref]),
      };
      if (isRequired) requiredFields.add(jsonKey);
    }

    components[schemaName] = SchemaObject(
      type: 'object',
      properties: properties.isEmpty ? null : properties,
      required: requiredFields.isEmpty ? null : requiredFields,
    );
    _inProgressRequest.remove(cacheId);
    return SchemaRef('#/components/schemas/$schemaName');
  }

  String _resolveFieldJsonKeyForRequest(FieldElement field, String classKey) {
    final toJsonKey = toJsonKeyOverrides!(classKey)[field.name];
    if (toJsonKey != null && toJsonKey.isNotEmpty) return toJsonKey;
    return field.name;
  }

  SchemaNode resolveWithOverrides(
      DartType type, List<ExtractedBodyField> overrides,
      {String? source}) {
    final baseNode = resolve(type);
    if (overrides.isEmpty) return baseNode;
    if (baseNode is! SchemaRef) return baseNode;

    final baseName = _schemaNameFromRef(baseNode.ref);
    final baseSchema = components[baseName];
    if (baseSchema == null) return baseNode;

    return _applyFieldOverrides(baseName, baseSchema, overrides,
        source: source);
  }

  SchemaRef _applyFieldOverrides(
    String baseName,
    SchemaObject base,
    List<ExtractedBodyField> overrides, {
    String? source,
  }) {
    final topLevel = <String, ExtractedBodyField>{};
    final nested = <String, List<ExtractedBodyField>>{};

    for (final o in overrides) {
      final dot = o.name.indexOf('.');
      if (dot == -1) {
        topLevel[o.name] = o;
      } else {
        final field = o.name.substring(0, dot);
        final rest = o.name.substring(dot + 1);
        nested.putIfAbsent(field, () => []).add(
              ExtractedBodyField(
                name: rest,
                required: o.required,
                type: o.type,
                arrayItemType: o.arrayItemType,
                enumValues: o.enumValues,
                typeSpecified: o.typeSpecified,
              ),
            );
      }
    }

    final props = <String, SchemaNode>{...?base.properties};
    final req = <String>[...?base.required];
    var anyChange = false;
    final notFound = <String>[];
    final noEffect = <String>[];

    for (final entry in topLevel.entries) {
      final key = _findPropertyKey(props, baseName, entry.key);
      if (key == null) {
        notFound.add(entry.key);
        _recordUnresolved(entry.key, baseName, source);
        continue;
      }

      final override = entry.value;
      var fieldChanged = false;
      var typeAlreadyMatches = false;

      if (override.typeSpecified) {
        if (_schemaMatchesOverride(props[key]!, override)) {
          typeAlreadyMatches = true;
        } else {
          props[key] = _schemaFromOverrideField(override);
          fieldChanged = true;
        }
      }

      final currentlyRequired = req.contains(key);
      if (override.required != currentlyRequired) {
        if (override.required) {
          req.add(key);
        } else {
          req.remove(key);
        }
        fieldChanged = true;
        if (typeAlreadyMatches) {
          final at = source != null ? '\n  → $source' : '';
          log.warning(
              '"$baseName" override "${override.name}": :type annotation is redundant (already matches base schema) — remove it.$at');
        }
      }

      if (!fieldChanged) noEffect.add(entry.key);
      anyChange = anyChange || fieldChanged;
    }

    for (final entry in nested.entries) {
      final key = _findPropertyKey(props, baseName, entry.key);
      if (key == null) {
        _recordUnresolved(entry.key, baseName, source);
        continue;
      }
      final updated = _applyNestedOverrides(props[key]!, entry.value);
      if (updated != null) {
        final existingRef =
            props[key] is SchemaRef ? (props[key] as SchemaRef).ref : null;
        final updatedRef = updated is SchemaRef ? updated.ref : null;
        final bothSameRef = existingRef != null && existingRef == updatedRef;
        if (!bothSameRef) {
          props[key] = updated;
          anyChange = true;
        }
      }
    }

    if (!anyChange) {
      final issues = <String>[];
      if (notFound.isNotEmpty) {
        final fields = notFound.map((f) => '"$f"').join(', ');
        issues.add(
            '$fields not found — check the Dart field name, not the JSON key');
      }
      if (noEffect.isNotEmpty) {
        final fields = noEffect.map((f) => '"$f"').join(', ');
        issues.add(
            '$fields ${noEffect.length == 1 ? 'already matches' : 'already match'} base schema (type and required status unchanged)');
      }
      final detail = issues.isEmpty ? 'no changes detected' : issues.join('; ');
      final at = source != null ? '\n  → $source' : '';
      log.warning(
          '"$baseName" body overrides had no effect ($detail) — base schema reused.$at');
      return SchemaRef('#/components/schemas/$baseName');
    }

    if (notFound.isNotEmpty) {
      final fields = notFound.map((f) => '"$f"').join(', ');
      final at = source != null ? '\n  → $source' : '';
      log.warning(
        '"$baseName" body override${notFound.length == 1 ? '' : 's'} $fields not found — skipped. Use the Dart field name, not the JSON key.$at',
      );
    }

    final newName = _uniqueSchemaName(baseName);
    components[newName] = SchemaObject(
      type: base.type,
      format: base.format,
      description: base.description,
      nullable: base.nullable,
      defaultValue: base.defaultValue,
      properties: props.isEmpty ? null : props,
      required: req.isEmpty ? null : req,
      additionalPropertiesAllowed: base.additionalPropertiesAllowed,
      additionalProperties: base.additionalProperties,
      items: base.items,
      enumValues: base.enumValues,
      example: base.example,
      allOf: base.allOf,
      minimum: base.minimum,
      maximum: base.maximum,
    );

    // Propagate the dart field name index to the derived schema so field-name
    // overrides on the derived schema still resolve correctly.
    final baseIndex = _dartFieldNames[baseName];
    if (baseIndex != null) _dartFieldNames[newName] = Map.of(baseIndex);

    return SchemaRef('#/components/schemas/$newName');
  }

  SchemaNode _schemaFromOverrideField(ExtractedBodyField f) {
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

  bool _schemaMatchesOverride(
      SchemaNode existing, ExtractedBodyField override) {
    if (existing is! SchemaObject) return false;
    if (override.enumValues != null && override.enumValues!.isNotEmpty) {
      if (existing.type != 'string' || existing.enumValues == null)
        return false;
      final a = existing.enumValues!.toSet();
      final b = override.enumValues!.toSet();
      return a.length == b.length && a.containsAll(b);
    }
    if (override.type == 'array') {
      final itemType = override.arrayItemType ?? 'string';
      return existing.type == 'array' &&
          existing.items is SchemaObject &&
          (existing.items as SchemaObject).type == itemType;
    }
    return existing.type == override.type &&
        existing.minimum == override.minimum &&
        existing.maximum == override.maximum;
  }

  SchemaNode? _applyNestedOverrides(
      SchemaNode fieldSchema, List<ExtractedBodyField> overrides) {
    if (fieldSchema is SchemaRef) {
      final name = _schemaNameFromRef(fieldSchema.ref);
      final schema = components[name];
      if (schema == null) return null;
      return _applyFieldOverrides(name, schema, overrides);
    }
    if (fieldSchema is SchemaObject && fieldSchema.allOf != null) {
      for (final item in fieldSchema.allOf!) {
        if (item is SchemaRef) {
          final name = _schemaNameFromRef(item.ref);
          final schema = components[name];
          if (schema == null) continue;
          final newRef = _applyFieldOverrides(name, schema, overrides);
          return SchemaObject(nullable: fieldSchema.nullable, allOf: [newRef]);
        }
      }
    }
    if (fieldSchema is SchemaObject &&
        fieldSchema.type == 'array' &&
        fieldSchema.items != null) {
      final updatedItems = _applyNestedOverrides(fieldSchema.items!, overrides);
      if (updatedItems == null) return null;
      final existingRef = fieldSchema.items is SchemaRef
          ? (fieldSchema.items as SchemaRef).ref
          : null;
      final updatedRef = updatedItems is SchemaRef ? updatedItems.ref : null;
      if (existingRef != null && existingRef == updatedRef) return null;
      return SchemaObject(
          type: 'array', items: updatedItems, nullable: fieldSchema.nullable);
    }
    return null;
  }

  /// Resolves the actual property map key for [fieldName] in [schemaName].
  ///
  /// 1. Exact match by JSON key (covers the common case where Dart name == JSON key).
  /// 2. Dart-field-name lookup via [_dartFieldNames] (covers snake_case JSON
  ///    keys mapped from camelCase Dart names, or any @JsonKey rename).
  ///
  /// Strips trailing `[]` so array-traversal paths like `'items[]'` resolve to `'items'`.
  String? _findPropertyKey(
      Map<String, SchemaNode> props, String schemaName, String fieldName) {
    final cleanName = fieldName.endsWith('[]')
        ? fieldName.substring(0, fieldName.length - 2)
        : fieldName;
    if (props.containsKey(cleanName)) return cleanName;
    final jsonKey = _dartFieldNames[schemaName]?[cleanName];
    if (jsonKey != null && props.containsKey(jsonKey)) return jsonKey;
    return null;
  }

  String _schemaNameFromRef(String ref) => ref.split('/').last;

  void _recordUnresolved(String field, String schema, String? source) {
    final at = source != null ? ' ($source)' : '';
    unresolvedOverrides.add('"$field" on schema "$schema"$at');
  }
}
