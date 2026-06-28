import 'dart:io';

import 'package:scout_cli/scout_cli.dart';
import 'package:scout_mcp/scout_mcp.dart';

/// Entry point for `scout serve`.
///
/// Usage:
///   dart run scout_mcp:scout_serve --mcp --transport stdio
///   dart run scout_mcp:scout_serve --rest --port 4242
///   dart run scout_mcp:scout_serve           # both (default)
///
/// MCP config for Claude Code (.claude/settings.json):
/// {
///   "mcpServers": {
///     "scout": {
///       "command": "dart",
///       "args": ["run", "scout_mcp:scout_serve", "--mcp", "--transport", "stdio"]
///     }
///   }
/// }
void main(List<String> args) async {
  var mcp = false;
  var rest = false;
  var transport = 'stdio';
  var port = 4242;
  var manifestPath = 'scout.manifest.json';

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--mcp':
        mcp = true;
      case '--rest':
        rest = true;
      case '--transport':
        transport = args[++i];
      case '--port':
        port = int.parse(args[++i]);
      case '--manifest':
        manifestPath = args[++i];
    }
  }

  // Default: both MCP (stdio) and REST.
  if (!mcp && !rest) {
    mcp = true;
    rest = true;
  }

  final reader = ManifestReader(path: manifestPath);
  try {
    reader.load();
  } catch (e) {
    stderr.writeln('Error: $e');
    exit(1);
  }

  final query = CapabilityQuery(reader);
  final appName = reader.app['name'] ?? 'Unknown App';
  final capCount = reader.capabilities.length;

  stderr.writeln('Scout serving $appName ($capCount capabilities)');
  stderr.writeln('  Manifest: $manifestPath');

  if (rest) {
    final api = RestApiServer(query, port: port);
    stderr.writeln('  REST API: http://localhost:$port/api/v1/');
    // Start REST in background.
    api.serve().catchError((e) {
      stderr.writeln('[scout_mcp] REST API error: $e');
    });
  }

  if (mcp && transport == 'stdio') {
    stderr.writeln('  MCP:      stdio transport');
    final server = McpServer(query);
    await server.serveStdio();
  }
}
