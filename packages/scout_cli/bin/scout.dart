import 'dart:io';

import 'package:scout_cli/src/commands/audit_command.dart';
import 'package:scout_cli/src/commands/diff_command.dart';
import 'package:scout_cli/src/commands/doctor_command.dart';
import 'package:scout_cli/src/commands/export_command.dart';
import 'package:scout_cli/src/commands/graph_command.dart';
import 'package:scout_cli/src/commands/init_command.dart';
import 'package:scout_cli/src/commands/scan_command.dart';
import 'package:scout_cli/src/commands/validate_command.dart';
import 'package:scout_cli/src/commands/visualize_command.dart';
import 'package:scout_cli/src/manifest_reader.dart';

const _version = '0.1.0';

const _help = '''
Scout — Application Capability Intelligence Platform

Usage:  scout <command> [options]

Commands:
  init        Bootstrap Scout in a Flutter project
  scan        Regenerate scout.manifest.json via build_runner
  doctor      Diagnose setup issues

  graph       Inspect the capability graph
  validate    Validate manifest completeness (CI gate)
  diff        Compare two manifests — exit 1 on breaking changes
  visualize   Generate a shareable HTML capability map
  export      Export manifest as Markdown, CSV, or JSON
  audit       GDPR record, permission matrix, ownership report

  version     Print Scout version

Options:
  --manifest <path>   Path to scout.manifest.json (default: scout.manifest.json)
  --help              Show this help

Run `scout <command> --help` for command-specific options.
''';

// Commands that do not require a pre-loaded manifest.
const _noManifestCommands = {
  'init',
  'scan',
  'diff',
  'doctor',
  'version',
  'help',
  '--help',
  '--version'
};

void main(List<String> args) {
  if (args.isEmpty || args.first == '--help' || args.first == 'help') {
    stdout.write(_help);
    exit(0);
  }

  if (args.first == 'version' || args.first == '--version') {
    stdout.writeln('scout $_version');
    exit(0);
  }

  // Extract --manifest option before dispatching.
  var manifestPath = 'scout.manifest.json';
  final rest = <String>[];
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--manifest' && i + 1 < args.length) {
      manifestPath = args[++i];
    } else {
      rest.add(args[i]);
    }
  }

  final command = rest.first;
  final commandArgs = rest.skip(1).toList();

  // Commands that don't require a pre-loaded manifest.
  if (command == 'diff') exit(runDiff(commandArgs));
  if (command == 'doctor') exit(runDoctor());

  if (_noManifestCommands.contains(command)) {
    switch (command) {
      case 'init':
        exit(runInit(commandArgs));
      case 'scan':
        exit(runScan(commandArgs));
    }
  }

  // All other commands require a loaded manifest.
  final reader = ManifestReader(path: manifestPath);
  try {
    reader.load();
  } catch (e) {
    stderr.writeln('Error: $e');
    stderr.writeln(
        'Run `scout init` to set up Scout, then `scout scan` to generate the manifest.');
    exit(1);
  }

  switch (command) {
    case 'graph':
      runGraph(commandArgs, reader);
    case 'validate':
      exit(runValidate(reader));
    case 'visualize':
      exit(runVisualize(commandArgs, reader));
    case 'audit':
      exit(runAudit(commandArgs, reader));
    case 'export':
      exit(runExport(commandArgs, reader));
    default:
      stderr.writeln('Unknown command: $command');
      stderr.writeln('Run `scout --help` for available commands.');
      exit(1);
  }
}
