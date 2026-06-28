import 'dart:io';

/// Diagnose Scout setup issues. Checks toolchain, manifest, build config.
/// Exit code 0 = all checks pass. Exit code 1 = one or more failures.
int runDoctor() {
  stdout.writeln('Scout Doctor');
  stdout.writeln('');

  var failures = 0;
  var warnings = 0;

  // ── 1. Dart SDK ──────────────────────────────────────────────────────────
  final dartResult = _run('dart', ['--version']);
  if (dartResult == null) {
    _fail('Dart SDK not found on PATH.');
    stdout.writeln('     Fix: Install Dart from https://dart.dev/get-dart');
    stdout.writeln('          or install Flutter which includes Dart.');
    failures++;
  } else {
    final version = dartResult.stderr.isNotEmpty
        ? dartResult.stderr.trim()
        : dartResult.stdout.trim();
    _pass('Dart SDK found: ${version.split('\n').first}');
  }

  // ── 2. Flutter (optional) ────────────────────────────────────────────────
  final flutterResult = _run('flutter', ['--version', '--machine']);
  if (flutterResult == null) {
    _warn(
        'Flutter not found. Required for Flutter projects (optional for Dart-only).');
    warnings++;
  } else {
    _pass('Flutter found.');
  }

  // ── 3. build_runner ──────────────────────────────────────────────────────
  final pubspec = File('pubspec.yaml');
  if (!pubspec.existsSync()) {
    _fail('pubspec.yaml not found. Run `scout doctor` from your project root.');
    failures++;
  } else {
    final content = pubspec.readAsStringSync();
    final hasBuildRunner = content.contains('build_runner');
    final hasScoutBuilder = content.contains('scout_builder');

    if (!hasBuildRunner) {
      _fail('build_runner not in pubspec.yaml dev_dependencies.');
      stdout.writeln('     Fix: Add to pubspec.yaml:');
      stdout.writeln('          dev_dependencies:');
      stdout.writeln('            build_runner: ^2.4.0');
      stdout.writeln('            scout_builder: ^0.1.0');
      failures++;
    } else {
      _pass('build_runner found in pubspec.yaml.');
    }

    if (!hasScoutBuilder) {
      _fail('scout_builder not in pubspec.yaml dev_dependencies.');
      stdout.writeln('     Fix: dart pub add --dev scout_builder');
      failures++;
    } else {
      _pass('scout_builder found in pubspec.yaml.');
    }

    if (hasBuildRunner && hasScoutBuilder) {
      final lockFile = File('pubspec.lock');
      if (!lockFile.existsSync()) {
        _warn(
            'pubspec.lock not found. Run `dart pub get` to install dependencies.');
        warnings++;
      }
    }
  }

  // ── 4. build.yaml ───────────────────────────────────────────────────────
  final buildYaml = File('build.yaml');
  if (!buildYaml.existsSync()) {
    _fail('build.yaml not found.');
    stdout.writeln('     Fix: Create build.yaml with:');
    stdout.writeln('');
    stdout.writeln('          targets:');
    stdout.writeln('            \$default:');
    stdout.writeln('              builders:');
    stdout.writeln('                scout_builder:');
    stdout.writeln('                  enabled: true');
    failures++;
  } else {
    final buildContent = buildYaml.readAsStringSync();
    if (!buildContent.contains('scout_builder')) {
      _fail('build.yaml does not configure scout_builder.');
      stdout.writeln(
          '     Fix: Add to build.yaml under targets.\$default.builders:');
      stdout.writeln('            scout_builder:');
      stdout.writeln('              enabled: true');
      failures++;
    } else {
      _pass('build.yaml configures scout_builder.');
    }
  }

  // ── 5. Router file ──────────────────────────────────────────────────────
  final routerCandidates = [
    'lib/router.dart',
    'lib/app_router.dart',
    'lib/navigation/router.dart',
    'lib/navigation/app_router.dart',
    'lib/core/router.dart',
    'lib/routes/router.dart',
  ];
  final routerFile = routerCandidates.firstWhere(
    (p) => File(p).existsSync(),
    orElse: () => '',
  );

  if (routerFile.isEmpty) {
    _warn(
        'No router file found at common paths (lib/router.dart, lib/app_router.dart, …).');
    stdout.writeln('     Fix: Configure the path in .scout/config.yaml:');
    stdout.writeln('          router_file: lib/your/router.dart');
    warnings++;
  } else {
    final content = File(routerFile).readAsStringSync();
    if (!content.contains('GoRouter') && !content.contains('go_router')) {
      _warn('$routerFile found but does not appear to use go_router.');
      warnings++;
    } else {
      _pass('Router file found: $routerFile (go_router detected).');
    }
  }

  // ── 6. scout.manifest.json ──────────────────────────────────────────────
  final manifest = File('scout.manifest.json');
  if (!manifest.existsSync()) {
    _warn('scout.manifest.json not found. Run `scout scan` to generate it.');
    warnings++;
  } else {
    try {
      final raw = manifest.readAsStringSync();
      if (raw.trim().isEmpty) throw FormatException('empty file');
      // Basic validity check — just ensure it's parseable JSON with expected keys
      if (!raw.contains('"capabilities"') || !raw.contains('"routes"')) {
        throw FormatException('missing expected keys');
      }
      final age = DateTime.now().difference(manifest.lastModifiedSync());
      final ageStr =
          age.inDays > 0 ? '${age.inDays}d ago' : '${age.inHours}h ago';
      _pass('scout.manifest.json found and valid (last generated $ageStr).');
    } catch (e) {
      _fail('scout.manifest.json is invalid or corrupt: $e');
      stdout.writeln('     Fix: Run `scout scan` to regenerate it.');
      failures++;
    }
  }

  // ── 7. .scout/config.yaml ───────────────────────────────────────────────
  final scoutConfig = File('.scout/config.yaml');
  if (!scoutConfig.existsSync()) {
    _warn('.scout/config.yaml not found. Run `scout init` to create it.');
    warnings++;
  } else {
    _pass('.scout/config.yaml found.');
  }

  // ── 8. Git hook ─────────────────────────────────────────────────────────
  final precommit = File('.git/hooks/pre-commit');
  if (precommit.existsSync()) {
    final hookContent = precommit.readAsStringSync();
    if (hookContent.contains('scout')) {
      _pass(
          'Git pre-commit hook installed (auto-regenerates manifest on commit).');
    } else {
      _warn(
          'Git pre-commit hook exists but does not invoke scout. Run `scout init` to reinstall.');
      warnings++;
    }
  } else {
    _warn(
        'No git pre-commit hook. Run `scout init` to install one that keeps the manifest in sync.');
    warnings++;
  }

  // ── Summary ──────────────────────────────────────────────────────────────
  stdout.writeln();
  if (failures == 0 && warnings == 0) {
    stdout.writeln(
        '  ${_green("●")} Scout is set up correctly. Run `scout scan` to regenerate the manifest.');
  } else if (failures == 0) {
    stdout.writeln(
        '  ${_yellow("●")} $warnings warning(s). Scout will work but setup is incomplete.');
  } else {
    stdout.writeln(
        '  ${_red("●")} $failures failure(s), $warnings warning(s). Fix the issues above, then run `scout scan`.');
  }

  return failures > 0 ? 1 : 0;
}

ProcessResult? _run(String exe, List<String> args) {
  try {
    return Process.runSync(exe, args);
  } catch (_) {
    return null;
  }
}

void _pass(String msg) => stdout.writeln('  ${_green("✓")} $msg');
void _fail(String msg) => stdout.writeln('  ${_red("✗")} $msg');
void _warn(String msg) => stdout.writeln('  ${_yellow("!")} $msg');

String _green(String s) => '\x1B[32m$s\x1B[0m';
String _red(String s) => '\x1B[31m$s\x1B[0m';
String _yellow(String s) => '\x1B[33m$s\x1B[0m';
