import 'dart:convert';
import 'dart:io';

import 'capability_query.dart';

/// MCP server over stdio transport (JSON-RPC 2.0).
///
/// Tools: list_capabilities, get_capability, get_role_capabilities,
///        get_permission_matrix, check_access, find_capability_for_route,
///        get_app_context
class McpServer {
  final CapabilityQuery _query;

  McpServer(this._query);

  Future<void> serveStdio() async {
    stderr.writeln('[scout_mcp] MCP server started on stdio.');

    final reader =
        stdin.transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in reader) {
      if (line.trim().isEmpty) continue;
      try {
        final request = jsonDecode(line) as Map<String, dynamic>;
        final response = _handle(request);
        stdout.writeln(jsonEncode(response));
      } catch (e) {
        stdout.writeln(
            jsonEncode(_errorResponse(null, -32700, 'Parse error: $e')));
      }
    }
  }

  Map<String, dynamic> _handle(Map<String, dynamic> req) {
    final id = req['id'];
    final method = req['method'] as String?;
    final params = req['params'] as Map<String, dynamic>? ?? {};

    if (method == null) {
      return _errorResponse(id, -32600, 'Invalid request: missing method');
    }

    return switch (method) {
      'initialize' => _respond(id, {
          'protocolVersion': '2024-11-05',
          'capabilities': {'tools': {}},
          'serverInfo': {'name': 'scout', 'version': '0.1.0'},
        }),
      'tools/list' => _respond(id, {'tools': _toolDefinitions()}),
      'tools/call' => _handleToolCall(id, params),
      'notifications/initialized' => _respond(id, {}),
      _ => _errorResponse(id, -32601, 'Method not found: $method'),
    };
  }

  Map<String, dynamic> _handleToolCall(
      dynamic id, Map<String, dynamic> params) {
    final toolName = params['name'] as String?;
    final args = params['arguments'] as Map<String, dynamic>? ?? {};

    try {
      final result = switch (toolName) {
        'list_capabilities' => _toolListCapabilities(args),
        'get_capability' => _toolGetCapability(args),
        'get_role_capabilities' => _toolGetRoleCapabilities(args),
        'get_permission_matrix' => _toolGetPermissionMatrix(),
        'check_access' => _toolCheckAccess(args),
        'find_capability_for_route' => _toolFindForRoute(args),
        'get_app_context' => _toolGetAppContext(),
        _ => throw ArgumentError('Unknown tool: $toolName'),
      };

      return _respond(id, {
        'content': [
          {'type': 'text', 'text': jsonEncode(result)},
        ],
      });
    } catch (e) {
      return _respond(id, {
        'content': [
          {'type': 'text', 'text': 'Error: $e'},
        ],
        'isError': true,
      });
    }
  }

  dynamic _toolListCapabilities(Map<String, dynamic> args) {
    return _query.listCapabilities(
      role: args['role'] as String?,
      category: args['category'] as String?,
      access: args['access'] as String?,
      search: args['search'] as String?,
    );
  }

  dynamic _toolGetRoleCapabilities(Map<String, dynamic> args) {
    final role = args['role'] as String?;
    if (role == null || role.isEmpty) {
      throw ArgumentError('role parameter is required');
    }
    return _query.getRoleCapabilities(role);
  }

  dynamic _toolGetCapability(Map<String, dynamic> args) {
    final id = args['id'] as String?;
    if (id == null || id.isEmpty)
      throw ArgumentError('id parameter is required');
    final cap = _query.getCapability(id);
    if (cap == null) return {'error': 'Capability "$id" not found'};
    return cap;
  }

  dynamic _toolGetPermissionMatrix() {
    final caps = _query.listCapabilities();
    final roles = <String>{};
    for (final c in caps) {
      for (final p in (c['permissions'] as List? ?? []).cast<String>()) {
        roles.add(p.split(':').first);
      }
    }
    final sortedRoles = roles.toList()..sort();
    final matrix = <String, dynamic>{
      'roles': sortedRoles,
      'capabilities': caps.map((c) {
        final capRoles = (c['permissions'] as List? ?? [])
            .cast<String>()
            .map((p) => p.split(':').first)
            .toSet();
        return {
          'id': c['id'],
          'label': c['label'],
          'roles': sortedRoles.map((r) => capRoles.contains(r)).toList(),
        };
      }).toList(),
    };
    return matrix;
  }

  dynamic _toolCheckAccess(Map<String, dynamic> args) {
    final role = args['role'] as String?;
    final capId = args['capability_id'] as String?;
    if (role == null || role.isEmpty) throw ArgumentError('role is required');
    if (capId == null || capId.isEmpty)
      throw ArgumentError('capability_id is required');

    final cap = _query.getCapability(capId);
    if (cap == null)
      return {'allowed': false, 'reason': 'Capability "$capId" not found'};

    final perms = (cap['permissions'] as List? ?? []).cast<String>();
    final allowed =
        perms.any((p) => p.toLowerCase().contains(role.toLowerCase()));
    final validRoles = perms.map((p) => p.split(':').first).toSet().toList()
      ..sort();
    return {
      'allowed': allowed,
      'capability_id': capId,
      'role': role,
      'reason': allowed
          ? 'Role "$role" has permission for "${cap['label']}"'
          : 'Role "$role" not in allowed roles: $validRoles',
    };
  }

  dynamic _toolFindForRoute(Map<String, dynamic> args) {
    final path = args['path'] as String?;
    if (path == null || path.isEmpty) throw ArgumentError('path is required');
    final method = args['method'] as String?;
    return _query.findForRoute(path, method: method);
  }

  dynamic _toolGetAppContext() => _query.getAppContext();

  List<Map<String, dynamic>> _toolDefinitions() => [
        {
          'name': 'list_capabilities',
          'description':
              'List application capabilities. Optionally filter by role, category, access level, or keyword search.',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'role': {
                'type': 'string',
                'description': 'Filter by role name (e.g. "teacher")'
              },
              'category': {
                'type': 'string',
                'description': 'Filter by category (e.g. "attendance")',
              },
              'access': {
                'type': 'string',
                'enum': ['public', 'authenticated'],
                'description': 'Filter by access level',
              },
              'search': {
                'type': 'string',
                'description':
                    'Keyword search across ID, label, and description',
              },
            },
          },
        },
        {
          'name': 'get_role_capabilities',
          'description':
              'Get all capabilities available to a specific user role. '
                  'Use this to answer "what can a [role] do in this app?"',
          'inputSchema': {
            'type': 'object',
            'required': ['role'],
            'properties': {
              'role': {
                'type': 'string',
                'description':
                    'The user role (e.g. "teacher", "admin", "student")',
              },
            },
          },
        },
        {
          'name': 'get_capability',
          'description': 'Get full details for a single capability by ID.',
          'inputSchema': {
            'type': 'object',
            'required': ['id'],
            'properties': {
              'id': {
                'type': 'string',
                'description': 'Capability ID (snake_case)'
              },
            },
          },
        },
        {
          'name': 'get_permission_matrix',
          'description':
              'Returns the complete role × capability permission matrix as a table. '
                  'Useful for auditing which roles can access which features.',
          'inputSchema': {'type': 'object', 'properties': {}},
        },
        {
          'name': 'check_access',
          'description':
              'Check whether a specific role can use a specific capability.',
          'inputSchema': {
            'type': 'object',
            'required': ['role', 'capability_id'],
            'properties': {
              'role': {
                'type': 'string',
                'description': 'The user role to check'
              },
              'capability_id': {
                'type': 'string',
                'description': 'The capability ID to check'
              },
            },
          },
        },
        {
          'name': 'find_capability_for_route',
          'description': 'Find capabilities that handle a given route path.',
          'inputSchema': {
            'type': 'object',
            'required': ['path'],
            'properties': {
              'path': {
                'type': 'string',
                'description': 'Route path (e.g. "/attendance/mark")'
              },
              'method': {
                'type': 'string',
                'description': 'HTTP method hint (e.g. "POST"), optional',
              },
            },
          },
        },
        {
          'name': 'get_app_context',
          'description':
              'Get a full summary of the application: all capabilities, categories, '
                  'routes, and metadata. Use this for broad "what does this app do?" questions.',
          'inputSchema': {'type': 'object', 'properties': {}},
        },
      ];

  Map<String, dynamic> _respond(dynamic id, dynamic result) => {
        'jsonrpc': '2.0',
        'id': id,
        'result': result,
      };

  Map<String, dynamic> _errorResponse(dynamic id, int code, String message) => {
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': code, 'message': message},
      };
}
