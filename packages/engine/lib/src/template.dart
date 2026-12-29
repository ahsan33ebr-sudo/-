/// Placeholder substitution for code templates.
///
/// `{{name}}` and `{{name.key}}` are replaced by [vars]. An unknown placeholder
/// is an error (never silently emitted) so that broken templates cannot reach
/// generated code.
library;

final RegExp _placeholder = RegExp(r'\{\{([A-Za-z0-9_.]+)\}\}');

class TemplateError implements Exception {
  final String message;
  TemplateError(this.message);
  @override
  String toString() => 'TemplateError: $message';
}

String resolveTemplate(String template, Map<String, String> vars, {String where = ''}) {
  return template.replaceAllMapped(_placeholder, (m) {
    final key = m.group(1)!;
    final value = vars[key];
    if (value == null) {
      throw TemplateError('Unresolved placeholder {{$key}}${where.isEmpty ? '' : ' in $where'}');
    }
    return value;
  });
}
