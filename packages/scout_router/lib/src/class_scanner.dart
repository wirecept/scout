import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

import 'models/route_info.dart';

class ClassScanner {
  final Map<String, List<FieldEntry>> _classes = {};

  void scanSource(String source) {
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    for (final decl in unit.declarations) {
      if (decl is! ClassDeclaration) continue;
      final className = decl.name.lexeme;
      if (_classes.containsKey(className)) continue;

      final fields = <FieldEntry>[];
      for (final member in decl.members) {
        if (member is! FieldDeclaration || member.isStatic) continue;
        final rawType = member.fields.type?.toSource() ?? 'dynamic';
        final isNullable = rawType.endsWith('?');
        final cleanType =
            isNullable ? rawType.substring(0, rawType.length - 1) : rawType;
        for (final v in member.fields.variables) {
          if (v.name.lexeme.startsWith('_')) continue;
          fields.add(FieldEntry(
              name: v.name.lexeme, type: cleanType, required: !isNullable));
        }
      }

      if (fields.isNotEmpty) _classes[className] = fields;
    }
  }

  List<FieldEntry> fieldsFor(String typeName) {
    final base = typeName.replaceAll('?', '').split('<').first.trim();
    return _classes[base] ?? const [];
  }
}
