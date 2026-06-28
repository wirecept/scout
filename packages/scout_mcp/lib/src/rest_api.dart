import 'dart:convert';
import 'dart:io';

import 'capability_query.dart';

/// Minimal HTTP REST API server.
/// Exposes the capability manifest over HTTP at port 4242 (default).
class RestApiServer {
  final CapabilityQuery _query;
  final int port;

  RestApiServer(this._query, {this.port = 4242});

  Future<void> serve() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    stderr.writeln('[scout_mcp] REST API listening on http://localhost:$port');

    await for (final req in server) {
      _handle(req);
    }
  }

  Future<void> _handle(HttpRequest req) async {
    req.response.headers
      ..set('Content-Type', 'application/json; charset=utf-8')
      ..set('Access-Control-Allow-Origin', '*');

    try {
      final path = req.uri.path;
      final query = req.uri.queryParameters;

      if (path == '/api/v1/capabilities') {
        _json(
          req,
          _query.listCapabilities(
            role: query['role'],
            category: query['category'],
            access: query['access'],
            search: query['search'],
          ),
        );
      } else if (path.startsWith('/api/v1/capabilities/')) {
        final id = path.substring('/api/v1/capabilities/'.length);
        final cap = _query.getCapability(id);
        if (cap == null) {
          _notFound(req, 'Capability "$id" not found.');
        } else {
          _json(req, cap);
        }
      } else if (path.startsWith('/api/v1/roles/') &&
          path.endsWith('/capabilities')) {
        final role = path
            .substring('/api/v1/roles/'.length)
            .replaceAll('/capabilities', '');
        _json(req, _query.getRoleCapabilities(role));
      } else if (path == '/api/v1/graph') {
        _json(req, _query.getAppContext());
      } else if (path == '/api/v1/health') {
        _json(req, {
          'status': 'ok',
          'generated_at': _query.getAppContext()['generated_at']
        });
      } else if (path == '/manifest.json') {
        _json(req, _query.getAppContext());
      } else {
        _notFound(req, 'Unknown path: $path');
      }
    } catch (e) {
      req.response
        ..statusCode = HttpStatus.internalServerError
        ..write(jsonEncode({'error': e.toString()}));
      await req.response.close();
    }
  }

  void _json(HttpRequest req, dynamic data) {
    req.response
      ..statusCode = HttpStatus.ok
      ..write(jsonEncode(data));
    req.response.close();
  }

  void _notFound(HttpRequest req, String msg) {
    req.response
      ..statusCode = HttpStatus.notFound
      ..write(jsonEncode({'error': msg}));
    req.response.close();
  }
}
