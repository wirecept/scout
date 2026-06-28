import 'dart:io';

/// Runs build_runner to regenerate scout.manifest.json.
///
/// Wraps `dart run build_runner build` with Scout-specific output formatting.
/// Pass `--validate` to run `scout validate` after a successful scan.
int runScan(List<String> args) {
  var validate = false;
  var quiet = false;
  var strict = false;

  for (final arg in args) {
    switch (arg) {
      case '--validate':
        validate = true;
      case '--quiet':
        quiet = false; // keep output visible by default for scan
      case '--strict':
        strict = true;
        validate = true;
    }
  }

  if (!quiet) stdout.writeln('Running scout scan...');

  final result = Process.runSync('dart', [
    'run',
    'build_runner',
    'build',
    '--delete-conflicting-outputs',
  ]);

  if (result.exitCode != 0) {
    stderr.writeln('build_runner failed:');
    stderr.writeln(result.stderr);
    return 1;
  }

  if (!quiet) {
    // Extract scout_builder log lines from build_runner output.
    final output = result.stdout as String;
    final scoutLines = output
        .split('\n')
        .where((l) => l.contains('[scout_builder]'))
        .join('\n');

    if (scoutLines.isNotEmpty) {
      stdout.writeln(scoutLines);
    } else {
      stdout.writeln('  scout.manifest.json updated.');
    }
  }

  if (validate) {
    stdout.writeln();
    final manifestFile = File('scout.manifest.json');
    if (!manifestFile.existsSync()) {
      stderr.writeln(
          '  scout.manifest.json not found after build. Check build configuration.');
      return 1;
    }

    // Run validate as a subprocess so it uses the same binary.
    final validateResult = Process.runSync(Platform.resolvedExecutable, [
      Platform.script.toFilePath(),
      'validate',
    ]);
    stdout.write(validateResult.stdout);
    if (strict && validateResult.exitCode != 0) {
      return validateResult.exitCode;
    }
  }

  return 0;
}
