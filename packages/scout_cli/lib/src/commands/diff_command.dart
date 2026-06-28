import 'dart:io';

import '../manifest_reader.dart';

/// Compares two scout.manifest.json files and reports capability changes.
/// Breaking changes: removed capabilities, narrowed permissions, narrowed access.
/// Exit code 0 = no breaking changes. Exit code 1 = breaking changes found.
int runDiff(List<String> args) {
  var baselinePath = '';
  var headPath = '';
  var failOnAdded = false;

  final rest = <String>[];
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--fail-on-added':
        failOnAdded = true;
      default:
        rest.add(args[i]);
    }
  }

  if (rest.length < 2) {
    stderr.writeln(
        'Usage: scout diff <baseline.json> <head.json> [--fail-on-added]');
    stderr.writeln('');
    stderr.writeln('Example (CI):');
    stderr.writeln('  git show HEAD~1:scout.manifest.json > /tmp/base.json');
    stderr.writeln('  scout diff /tmp/base.json scout.manifest.json');
    return 1;
  }

  baselinePath = rest[0];
  headPath = rest[1];

  final baseline = ManifestReader(path: baselinePath);
  final head = ManifestReader(path: headPath);

  try {
    baseline.load();
  } catch (e) {
    stderr.writeln('Error loading baseline: $e');
    return 1;
  }
  try {
    head.load();
  } catch (e) {
    stderr.writeln('Error loading head: $e');
    return 1;
  }

  final baseApp = baseline.app['name'] ?? 'unknown';
  final headApp = head.app['name'] ?? 'unknown';

  stdout.writeln('Scout Diff');
  stdout
      .writeln('  Baseline: $baselinePath (${baseline.app['version'] ?? '?'})');
  stdout.writeln('  Head:     $headPath (${head.app['version'] ?? '?'})');
  if (baseApp != headApp) {
    stdout.writeln(
        '  \x1B[33mWARN\x1B[0m App name changed: "$baseApp" → "$headApp"');
  }
  stdout.writeln();

  final baseCaps = {
    for (final c in baseline.capabilities) c['id'] as String: c
  };
  final headCaps = {for (final c in head.capabilities) c['id'] as String: c};

  final removedIds = baseCaps.keys.toSet().difference(headCaps.keys.toSet());
  final addedIds = headCaps.keys.toSet().difference(baseCaps.keys.toSet());
  final commonIds = baseCaps.keys.toSet().intersection(headCaps.keys.toSet());

  final breaking = <String>[];
  final info = <String>[];

  // Removed capabilities — always breaking.
  for (final id in (removedIds.toList()..sort())) {
    final c = baseCaps[id]!;
    final owner = c['owner'] as String?;
    final ownerNote = owner != null ? '  [owner: $owner]' : '';
    breaking.add('  \x1B[31m- REMOVED\x1B[0m  $id  "${c['label']}"$ownerNote');
  }

  // Narrowed permissions — breaking.
  for (final id in commonIds.toList()..sort()) {
    final base = baseCaps[id]!;
    final curr = headCaps[id]!;

    final basePerms =
        (base['permissions'] as List? ?? []).cast<String>().toSet();
    final currPerms =
        (curr['permissions'] as List? ?? []).cast<String>().toSet();
    final removedPerms = basePerms.difference(currPerms);
    if (removedPerms.isNotEmpty) {
      final owner = base['owner'] as String?;
      final ownerNote = owner != null ? '  [owner: $owner]' : '';
      breaking.add(
        '  \x1B[31m- NARROWED\x1B[0m $id  permissions removed: ${removedPerms.toList()..sort()}$ownerNote',
      );
    }

    // Access level narrowed (public → authenticated).
    final baseAuth = base['requires_auth'] as bool? ?? false;
    final currAuth = curr['requires_auth'] as bool? ?? false;
    if (!baseAuth && currAuth) {
      breaking.add(
          '  \x1B[31m- GATED\x1B[0m    $id  access changed: public → authenticated');
    }

    // Added permissions and removed auth gate — info only.
    final addedPerms = currPerms.difference(basePerms);
    if (addedPerms.isNotEmpty) {
      info.add(
          '  \x1B[36m+ PERMS\x1B[0m    $id  permissions added: ${addedPerms.toList()..sort()}');
    }
    if (baseAuth && !currAuth) {
      info.add(
          '  \x1B[36m~ OPENED\x1B[0m   $id  access changed: authenticated → public');
    }
  }

  // Added capabilities — info only (unless --fail-on-added).
  for (final id in addedIds.toList()..sort()) {
    final c = headCaps[id]!;
    final tier = c['discovery_tier'] == 'annotated' ? '●' : '○';
    info.add('  \x1B[32m+ ADDED\x1B[0m    $tier $id  "${c['label']}"');
  }

  // Print summary.
  if (breaking.isNotEmpty) {
    stdout.writeln('Breaking Changes (${breaking.length}):');
    for (final line in breaking) {
      stdout.writeln(line);
    }
    stdout.writeln();
  }

  if (info.isNotEmpty) {
    stdout.writeln('Changes (${info.length}):');
    for (final line in info) {
      stdout.writeln(line);
    }
    stdout.writeln();
  }

  if (breaking.isEmpty && info.isEmpty) {
    stdout.writeln('  No changes detected.');
    stdout.writeln();
  }

  final exitBreaking = breaking.isNotEmpty;
  final exitAdded = failOnAdded && addedIds.isNotEmpty;

  if (exitBreaking || exitAdded) {
    stdout.writeln(
        '  Result: \x1B[31mFAIL\x1B[0m  ${breaking.length} breaking, ${info.length} info');
    return 1;
  }

  stdout.writeln(
      '  Result: \x1B[32mPASS\x1B[0m  ${addedIds.length} added, ${info.length} info');
  return 0;
}
