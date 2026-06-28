library scout_openapi;

/// Marks a class as an API service, grouping its methods under a single tag.
///
/// ```dart
/// @ApiService(basePath: '/pets', tag: 'Pets')
/// class PetService {
///   @Endpoint(path: '/', method: HttpMethod.get, summary: 'List all pets')
///   Future<List<Pet>> listPets() async { ... }
/// }
/// ```
class ApiService {
  final String basePath;
  final String? tag;
  final String? tagDescription;

  const ApiService({this.basePath = '', this.tag, this.tagDescription});
}

/// Marks a method as an API endpoint to include in the generated spec.
class Endpoint {
  final String path;
  final HttpMethod method;
  final String? summary;
  final String? description;
  final String? operationId;
  final bool deprecated;

  /// When `true`, this endpoint is tagged with `x-internal: true`.
  /// Set `exclude_internal: true` in `build.yaml` to omit these from the spec.
  final bool internal;

  final List<String> queryParams;

  /// Inline request body fields when [bodyType] is not set.
  /// When [bodyType] is also provided these act as **field overrides**: the
  /// generator creates a derived schema component (e.g. `MyModel2`) with the
  /// listed fields forced to required or optional, leaving the original schema
  /// unchanged.
  ///
  /// DSL syntax:
  ///   `'field'`                  required field (string type)
  ///   `'field?'`                 optional field
  ///   `'field:integer'`          required integer
  ///   `'field?:boolean'`         optional boolean
  ///   `'field:array'`            required array of strings
  ///   `'field:array[integer]'`   required array of integers
  ///   `'field:object'`           required opaque object
  ///   `'field:enum[a,b,c]'`      required enum-constrained string
  ///   `'field:integer(1,100)'`   required integer with min 1, max 100
  ///   `'field:integer(1,)'`      required integer with min 1 only
  ///   `'field:number(,99.9)'`    required number with max 99.9 only
  ///   `'a.b'`                    nested override — force `b` required in `a`
  ///   `'a.b?'`                   nested override — force `b` optional in `a`
  final List<String> body;

  /// Use a typed Dart model as the request body schema.
  /// When [body] is also provided, those entries act as field overrides and a
  /// derived schema (e.g. `MyModel2`) is generated.
  final Type? bodyType;

  /// If true, use [path] as-is and ignore [ApiService.basePath].
  final bool absolutePath;

  /// Custom HTTP response codes and their descriptions.
  ///
  /// Keys are HTTP status code strings (e.g. `'201'`, `'404'`).
  /// Values are the description text for that response.
  ///
  /// These are merged with the automatically generated responses.
  /// Providing a key that matches an auto-generated code (e.g. `'200'`)
  /// overrides the default description.
  ///
  /// Example:
  /// ```dart
  /// @Endpoint(
  ///   path: '/',
  ///   method: HttpMethod.post,
  ///   responses: {'201': 'Created', '409': 'Conflict'},
  /// )
  /// ```
  final Map<String, String> responses;

  const Endpoint({
    required this.path,
    required this.method,
    this.summary,
    this.description,
    this.operationId,
    this.deprecated = false,
    this.internal = false,
    this.queryParams = const [],
    this.body = const [],
    this.bodyType,
    this.absolutePath = false,
    this.responses = const {},
  });
}

/// Annotate a method or class with `@ApiIgnore` to exclude it from the
/// generated OpenAPI specification entirely.
///
/// Useful for utility methods in service classes that should not appear as
/// endpoints, or for draft endpoints not yet ready to be published.
///
/// ```dart
/// @ApiService(basePath: '/users')
/// class UserService {
///   @Endpoint(path: '/', method: HttpMethod.get)
///   Future<List<User>> listUsers() async { ... }
///
///   @ApiIgnore()
///   Future<void> _internalSync() async { ... }
/// }
/// ```
class ApiIgnore {
  const ApiIgnore();
}

enum HttpMethod {
  get,
  post,
  put,
  patch,
  delete,
  head,
  options;

  String get value => name.toLowerCase();
}
