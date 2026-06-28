import 'dart:io';

import '../manifest_reader.dart';

void runGraph(List<String> args, ManifestReader reader) {
  final sub = args.isNotEmpty ? args.first : 'show';

  switch (sub) {
    case 'show':
      _showCapabilities(args.skip(1).toList(), reader);
    case 'tree':
      _printTree(reader);
    case 'stats':
      _printStats(reader);
    default:
      stderr.writeln('Unknown graph subcommand: $sub');
      stderr.writeln('Available: show, tree, stats');
      exit(1);
  }
}

void _showCapabilities(List<String> args, ManifestReader reader) {
  String? filterCategory;
  String? filterAccess;
  var formatJson = false;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--filter':
        filterCategory = args[++i];
      case '--access':
        filterAccess = args[++i];
      case '--format':
        formatJson = args[++i] == 'json';
    }
  }

  var caps = reader.capabilities;
  if (filterCategory != null) {
    caps = caps.where((c) => c['category'] == filterCategory).toList();
  }
  if (filterAccess != null) {
    caps = caps
        .where(
            (c) => (c['requires_auth'] == true) == (filterAccess != 'public'))
        .toList();
  }

  if (formatJson) {
    for (final c in caps) {
      stdout.writeln('${c['id']}');
    }
    return;
  }

  final byCategory = <String, List<Map<String, dynamic>>>{};
  for (final c in caps) {
    final cat = c['category'] as String? ?? 'general';
    byCategory.putIfAbsent(cat, () => []).add(c);
  }

  for (final entry in byCategory.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key))) {
    stdout.writeln('\n${_bold(entry.key.toUpperCase())}');
    for (final c in entry.value) {
      final tier = c['discovery_tier'] == 'annotated' ? '●' : '○';
      final auth = (c['requires_auth'] as bool? ?? false) ? '[auth]' : '[pub]';
      stdout.writeln('  $tier ${c['id']}  $auth  ${c['label']}');
      if (c['description'] != null) {
        stdout.writeln('    ${c['description']}');
      }
    }
  }
  stdout.writeln();
}

void _printTree(ManifestReader reader) {
  final routes = reader.routes;
  stdout.writeln('Route Tree');
  stdout.writeln('──────────');
  for (final r in routes) {
    final access = r['access'] as String? ?? '-';
    stdout.writeln('  ${r['path']}  [$access]');
  }
}

void _printStats(ManifestReader reader) {
  final caps = reader.capabilities;
  final annotated =
      caps.where((c) => c['discovery_tier'] == 'annotated').length;
  final inferred = caps.length - annotated;
  final categories = caps.map((c) => c['category']).toSet().length;

  stdout.writeln('Scout Manifest Stats');
  stdout.writeln(
      '  App:          ${reader.app['name'] ?? '-'} v${reader.app['version'] ?? '-'}');
  stdout.writeln('  Generated:    ${reader.generatedAt}');
  stdout.writeln(
      '  Capabilities: ${caps.length} ($annotated annotated, $inferred inferred)');
  stdout.writeln('  Categories:   $categories');
  stdout.writeln('  Routes:       ${reader.routes.length}');
  stdout.writeln('  Workflows:    ${reader.workflows.length}');
}

String _bold(String s) => '\x1B[1m$s\x1B[0m';
