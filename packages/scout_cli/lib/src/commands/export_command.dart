import 'dart:convert';
import 'dart:io';

import '../manifest_reader.dart';

int runExport(List<String> args, ManifestReader reader) {
  var format = 'md';
  var outputPath = '';

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--format':
        if (i + 1 < args.length) format = args[++i];
      case '--output':
        if (i + 1 < args.length) outputPath = args[++i];
      case 'md':
      case 'csv':
      case 'json':
        format = args[i];
    }
  }

  final String content;
  switch (format) {
    case 'csv':
      content = _toCsv(reader);
    case 'json':
      content = _toJson(reader);
    case 'md':
    default:
      content = _toMarkdown(reader);
  }

  if (outputPath.isNotEmpty) {
    File(outputPath).writeAsStringSync(content);
    stdout.writeln('Scout Export');
    stdout.writeln('  Format: $format');
    stdout.writeln('  Output: $outputPath');
    stdout.writeln('  Capabilities: ${reader.capabilities.length}');
  } else {
    stdout.write(content);
  }

  return 0;
}

String _toMarkdown(ManifestReader reader) {
  final app = reader.app;
  final caps = reader.capabilities;
  final buf = StringBuffer();

  buf.writeln('# ${app['name'] ?? 'App'} — Capability Map');
  buf.writeln('');
  buf.writeln('**Version:** ${app['version'] ?? '?'}  ');
  buf.writeln('**Generated:** ${reader.generatedAt}  ');
  buf.writeln('**Capabilities:** ${caps.length}');
  buf.writeln('');

  final byCategory = <String, List<Map<String, dynamic>>>{};
  for (final c in caps) {
    byCategory
        .putIfAbsent(c['category'] as String? ?? 'general', () => [])
        .add(c);
  }

  for (final entry in byCategory.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key))) {
    final catTitle = entry.key
        .split(RegExp(r'[-_]'))
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
    buf.writeln('## $catTitle');
    buf.writeln('');
    buf.writeln('| ID | Label | Auth | Roles | GDPR | Offline | Tier |');
    buf.writeln('|---|---|---|---|---|---|---|');
    for (final c in entry.value) {
      final roles = (c['permissions'] as List? ?? [])
          .cast<String>()
          .map((p) => p.split(':').first)
          .toSet()
          .toList()
        ..sort();
      final auth = (c['requires_auth'] as bool? ?? false) ? '✓' : '—';
      final gdpr = c['gdpr_class'] as String? ?? 'none';
      final offline = (c['offline_capable'] as bool? ?? false) ? '✓' : '—';
      final tier =
          c['discovery_tier'] == 'annotated' ? '● annotated' : '○ inferred';
      final roleStr = roles.isEmpty ? 'public' : roles.join(', ');
      buf.writeln(
          '| `${c['id']}` | ${c['label']} | $auth | $roleStr | $gdpr | $offline | $tier |');
    }
    buf.writeln('');
  }

  // Workflows
  final workflows = reader.workflows;
  if (workflows.isNotEmpty) {
    buf.writeln('## Workflows');
    buf.writeln('');
    for (final w in workflows) {
      buf.writeln('### ${w['label']}');
      if (w['description'] != null) buf.writeln('');
      if (w['description'] != null) buf.writeln('${w['description']}');
      buf.writeln('');
      final steps = (w['steps'] as List? ?? []).cast<Map<String, dynamic>>();
      steps.sort((a, b) =>
          (a['order'] as int? ?? 0).compareTo(b['order'] as int? ?? 0));
      for (final s in steps) {
        final opt = (s['optional'] as bool? ?? false) ? ' _(optional)_' : '';
        buf.writeln(
            '${s['order']}. `${s['capability_id']}`${s['description'] != null ? ' — ${s['description']}' : ''}$opt');
      }
      buf.writeln('');
    }
  }

  return buf.toString();
}

String _toCsv(ManifestReader reader) {
  final caps = reader.capabilities;
  final buf = StringBuffer();

  buf.writeln(
      'id,label,category,requires_auth,discovery_tier,confidence,gdpr_class,offline_capable,roles,owner');

  for (final c in caps) {
    final roles = (c['permissions'] as List? ?? [])
        .cast<String>()
        .map((p) => p.split(':').first)
        .toSet()
        .toList()
      ..sort();
    final row = [
      _csvField(c['id'] as String? ?? ''),
      _csvField(c['label'] as String? ?? ''),
      _csvField(c['category'] as String? ?? ''),
      (c['requires_auth'] as bool? ?? false) ? 'true' : 'false',
      _csvField(c['discovery_tier'] as String? ?? ''),
      '${c['confidence'] ?? 1.0}',
      _csvField(c['gdpr_class'] as String? ?? 'none'),
      (c['offline_capable'] as bool? ?? false) ? 'true' : 'false',
      _csvField(roles.join(';')),
      _csvField(c['owner'] as String? ?? ''),
    ];
    buf.writeln(row.join(','));
  }

  return buf.toString();
}

String _toJson(ManifestReader reader) {
  const encoder = JsonEncoder.withIndent('  ');
  return encoder.convert({
    'app': reader.app,
    'generated_at': reader.generatedAt,
    'capabilities': reader.capabilities,
    'routes': reader.routes,
    'workflows': reader.workflows,
  });
}

String _csvField(String s) {
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}
