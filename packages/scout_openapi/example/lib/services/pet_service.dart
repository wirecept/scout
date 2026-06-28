import 'package:scout_openapi/scout_openapi.dart';

// --- Models ---

class Pet {
  final int id;
  final String name;
  final String? tag;
  final PetStatus status;

  Pet({required this.id, required this.name, this.tag, required this.status});

  factory Pet.fromJson(Map<String, dynamic> json) => Pet(
        id: json['id'] as int,
        name: json['name'] as String,
        tag: json['tag'] as String?,
        status: PetStatus.values.byName(json['status'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (tag != null) 'tag': tag,
        'status': status.name,
      };
}

enum PetStatus { available, pending, sold }

/// Generic pagination envelope. Scout models `Page<Pet>` as a parameterized
/// schema (`PagePet`) with `items` resolved to an array of `Pet`, rather than
/// collapsing the wrapper to an opaque object.
class Page<T> {
  final List<T> items;
  final int total;
  final int page;

  Page({required this.items, required this.total, required this.page});
}

// --- Service ---

@ApiService(
    basePath: '/pets', tag: 'Pets', tagDescription: 'Operations on pets')
class PetService {
  @Endpoint(
    path: '/',
    method: HttpMethod.get,
    summary: 'List pets',
    description:
        'Returns a paginated list of pets, optionally filtered by status.',
    queryParams: [
      'page?:integer',
      'limit?:integer(1,100)',
      'status?:enum[available,pending,sold]'
    ],
  )
  Future<Page<Pet>> listPets() async => throw UnimplementedError();

  @Endpoint(
    path: '/{id:integer}',
    method: HttpMethod.get,
    summary: 'Get pet by ID',
  )
  Future<Pet> getPet() async => throw UnimplementedError();

  @Endpoint(
    path: '/',
    method: HttpMethod.post,
    summary: 'Create a pet',
    body: ['name', 'tag?', 'status:enum[available,pending,sold]'],
  )
  Future<Pet> createPet() async => throw UnimplementedError();

  @Endpoint(
    path: '/{id:integer}',
    method: HttpMethod.put,
    summary: 'Update a pet',
    bodyType: Pet,
    body: ['tag?'],
  )
  Future<Pet> updatePet() async => throw UnimplementedError();

  @Endpoint(
    path: '/{id:integer}',
    method: HttpMethod.delete,
    summary: 'Delete a pet',
  )
  Future<void> deletePet() async => throw UnimplementedError();
}

@ApiService(
    basePath: '/users', tag: 'Users', tagDescription: 'User account operations')
class UserService {
  @Endpoint(
    path: '/register',
    method: HttpMethod.post,
    summary: 'Register a new user',
    body: ['username', 'email', 'password'],
  )
  Future<Map<String, dynamic>> register() async => throw UnimplementedError();

  @Endpoint(
    path: '/login',
    method: HttpMethod.post,
    summary: 'Authenticate and receive a token',
    body: ['email', 'password'],
  )
  Future<Map<String, dynamic>> login() async => throw UnimplementedError();

  @Endpoint(
    path: '/health',
    method: HttpMethod.get,
    summary: 'Internal health probe',
    internal: true,
  )
  Future<Map<String, dynamic>> health() async => throw UnimplementedError();
}
