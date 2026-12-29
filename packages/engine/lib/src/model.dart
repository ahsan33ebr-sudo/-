/// Data model for the MicroBlock engine.
///
/// Every block is described by a [BlockDefinition]. Definitions are loaded
/// from JSON files (one per block) so that adding a new block never requires
/// touching the core engine — exactly as the product spec demands.
library;

import 'dart:convert';

/// Physical / logical pin capabilities used by the pin manager and board
/// packages.
enum PinKind {
  digital,
  analogIn,
  pwm,
  dac,
  interrupt,
  i2c,
  spi,
  uart,
  can,
  power,
  ground,
  reserved,
  boot,
  touch,
}

extension PinKindX on PinKind {
  static PinKind fromJson(String s) =>
      PinKind.values.firstWhere((e) => e.name == s, orElse: () => PinKind.digital);
}

/// The supported code-generation target languages.
enum Lang { cpp, micropython, python, csharp }

extension LangX on Lang {
  static Lang fromJson(String s) => Lang.values.firstWhere(
        (e) => e.name == s,
        orElse: () => Lang.cpp,
      );
  String get label => switch (this) {
        Lang.cpp => 'C++',
        Lang.micropython => 'MicroPython',
        Lang.python => 'Python',
        Lang.csharp => 'C#',
      };
}

/// Data type flowing through a port / parameter.
enum DataType {
  boolT,
  intT,
  floatT,
  doubleT,
  stringT,
  anyT,
}

extension DataTypeX on DataType {
  static const _aliases = {
    'bool': DataType.boolT,
    'int': DataType.intT,
    'float': DataType.floatT,
    'double': DataType.doubleT,
    'string': DataType.stringT,
    'any': DataType.anyT,
  };

  /// Accepts canonical names (boolT) and short aliases (bool). Unknown names
  /// are an error: a silent fallback would hide wiring mistakes.
  static DataType fromJson(String s) {
    final alias = _aliases[s];
    if (alias != null) return alias;
    for (final e in DataType.values) {
      if (e.name == s) return e;
    }
    throw FormatException('Unknown data type "$s"');
  }

  String get cpp => switch (this) {
        DataType.boolT => 'bool',
        DataType.intT => 'int',
        DataType.floatT => 'float',
        DataType.doubleT => 'double',
        DataType.stringT => 'String',
        DataType.anyT => 'double',
      };
  String get py => switch (this) {
        DataType.boolT => 'bool',
        DataType.intT => 'int',
        DataType.floatT => 'float',
        DataType.doubleT => 'float',
        DataType.stringT => 'str',
        DataType.anyT => 'float',
      };
  String get cs => switch (this) {
        DataType.boolT => 'bool',
        DataType.intT => 'int',
        DataType.floatT => 'float',
        DataType.doubleT => 'double',
        DataType.stringT => 'string',
        DataType.anyT => 'double',
      };
}

/// A port (input or output) of a block.
class Port {
  final String name;
  final String labelFa;
  final String labelEn;
  final DataType type;
  final bool required;
  Port({
    required this.name,
    required this.labelFa,
    required this.labelEn,
    required this.type,
    this.required = true,
  });
  factory Port.fromJson(Map<String, dynamic> j) => Port(
        name: j['name'] as String,
        labelFa: j['label_fa'] as String? ?? j['name'] as String,
        labelEn: j['label_en'] as String? ?? j['name'] as String,
        type: DataTypeX.fromJson(j['type'] as String? ?? 'anyT'),
        required: j['required'] as bool? ?? true,
      );
}

/// A parameter the user edits in the inspector.
class Param {
  final String name;
  final String kind; // number | int | bool | string | pin | enum | float | list
  final String labelFa;
  final String labelEn;
  final dynamic defaultValue;
  final double? min;
  final double? max;
  final String? unit;
  final String? pinType; // when kind=='pin'
  final List<EnumOption>? options;
  Param({
    required this.name,
    required this.kind,
    required this.labelFa,
    required this.labelEn,
    required this.defaultValue,
    this.min,
    this.max,
    this.unit,
    this.pinType,
    this.options,
  });
  factory Param.fromJson(Map<String, dynamic> j) => Param(
        name: j['name'] as String,
        kind: j['kind'] as String? ?? 'number',
        labelFa: j['label_fa'] as String? ?? j['name'] as String,
        labelEn: j['label_en'] as String? ?? j['name'] as String,
        defaultValue: j['default'],
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
        unit: j['unit'] as String?,
        pinType: j['pin_type'] as String?,
        options: (j['options'] as List?)
            ?.map((e) => EnumOption.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class EnumOption {
  final String value;
  final String labelFa;
  final String labelEn;
  /// Code fragments per language key (e.g. {"cpp": "INPUT_PULLUP"}).
  /// Extra keys (e.g. "volts") are reachable from templates as {{param.key}}.
  final Map<String, String> code;
  EnumOption({required this.value, required this.labelFa, required this.labelEn, this.code = const {}});
  factory EnumOption.fromJson(Map<String, dynamic> j) => EnumOption(
        value: j['value'] as String,
        labelFa: j['label_fa'] as String? ?? j['value'] as String,
        labelEn: j['label_en'] as String? ?? j['value'] as String,
        code: (j['code'] as Map?)?.map((k, v) => MapEntry(k as String, v.toString())) ?? const {},
      );
}

/// Per-language code template.
///
/// Placeholders understood by the template engine:
///   {{param_name}}   -> the parameter value, formatted for the language
///   {{in_port}}      -> expression feeding this input (variable or literal)
///   {{out}}          -> this block's primary output variable
///   {{prefix}}       -> unique variable prefix for this block instance
///   {{_guard}}       -> sampling guard condition (true when it is time)
///
/// A block is one of:
///  - an *action* block: has `setup` and/or `loop` (side effects)
///  - a *value*  block: has `expr` (its value is assigned to `{{out}}`)
class CodeTemplate {
  final List<String>? state; // top-level state variable declarations
  final String? setup; // runs once in setup()
  final String? loop; // runs each loop() iteration (inside {{_guard}})
  final String? expr; // value expression assigned to {{out}}
  final Map<String, String>? meta;
  final List<String>? includes; // e.g. '#include <Servo.h>' (deduplicated per sketch)
  CodeTemplate({this.state, this.setup, this.loop, this.expr, this.meta, this.includes});
  factory CodeTemplate.fromJson(Map<String, dynamic> j) => CodeTemplate(
        includes: (j['includes'] as List?)?.map((e) => e as String).toList(),
        state: (j['state'] as List?)?.map((e) => e as String).toList(),
        setup: j['setup'] as String?,
        loop: j['loop'] as String?,
        expr: j['expr'] as String?,
        meta: (j['meta'] as Map?)?.map((k, v) => MapEntry(k as String, v as String)),
      );
}

/// Simulation model for the in-app simulator.
class SimModel {
  final String type; // clock | constant | math | comparison | if | sensor | io | passthrough
  final Map<String, dynamic> params;
  SimModel({required this.type, this.params = const {}});
  factory SimModel.fromJson(Map<String, dynamic> j) =>
      SimModel(type: j['type'] as String, params: Map<String, dynamic>.from(j['params'] ?? {}));
}

/// Localized help text shown when the user taps the "?" button on a block.
class GuideLocalized {
  final String purpose;
  final String inputs;
  final String outputs;
  final String params;
  final String formula;
  final String wiring;
  final String example;
  final String errors;
  GuideLocalized({
    this.purpose = '',
    this.inputs = '',
    this.outputs = '',
    this.params = '',
    this.formula = '',
    this.wiring = '',
    this.example = '',
    this.errors = '',
  });
  factory GuideLocalized.fromJson(Map<String, dynamic> j) => GuideLocalized(
        purpose: j['purpose'] as String? ?? '',
        inputs: j['inputs'] as String? ?? '',
        outputs: j['outputs'] as String? ?? '',
        params: j['params'] as String? ?? '',
        formula: j['formula'] as String? ?? '',
        wiring: j['wiring'] as String? ?? '',
        example: j['example'] as String? ?? '',
        errors: j['errors'] as String? ?? '',
      );
}

class BlockGuide {
  final GuideLocalized fa;
  final GuideLocalized en;
  BlockGuide({required this.fa, required this.en});
  factory BlockGuide.fromJson(Map<String, dynamic> j) => BlockGuide(
        fa: GuideLocalized.fromJson(j['fa'] as Map<String, dynamic>? ?? {}),
        en: GuideLocalized.fromJson(j['en'] as Map<String, dynamic>? ?? {}),
      );
}

/// The full, serializable definition of a single block type.
/// A bilingual safety warning attached to a block (mains, relay, motor, ...).
class SafetyNote {
  final String fa;
  final String en;
  const SafetyNote({required this.fa, required this.en});
}

class BlockDefinition {
  final String id;
  final String nameFa;
  final String nameEn;
  final String category;
  final String descFa;
  final String descEn;
  final List<Port> inputs;
  final List<Port> outputs;
  final List<Param> params;
  final List<String> boards; // supported board ids; empty = all boards
  final Map<Lang, CodeTemplate> code;
  final SimModel sim;
  final BlockGuide guide;
  final double sampleTime; // seconds; 0 = continuous / constant
  final bool isSource; // can start a chain (e.g. constant, clock)
  final List<SafetyNote> safety; // warnings shown whenever the block is in a project

  BlockDefinition({
    required this.id,
    required this.nameFa,
    required this.nameEn,
    required this.category,
    required this.descFa,
    required this.descEn,
    required this.inputs,
    required this.outputs,
    required this.params,
    required this.boards,
    required this.code,
    required this.sim,
    required this.guide,
    this.sampleTime = 0.01,
    this.isSource = false,
    this.safety = const [],
  });

  factory BlockDefinition.fromJson(Map<String, dynamic> j) {
    final codeMap = <Lang, CodeTemplate>{};
    final codeRaw = j['code'] as Map<String, dynamic>? ?? {};
    codeRaw.forEach((k, v) {
      codeMap[LangX.fromJson(k)] = CodeTemplate.fromJson(v as Map<String, dynamic>);
    });
    return BlockDefinition(
      id: j['id'] as String,
      nameFa: j['name_fa'] as String? ?? j['id'] as String,
      nameEn: j['name_en'] as String? ?? j['id'] as String,
      category: j['category'] as String? ?? 'misc',
      descFa: j['desc_fa'] as String? ?? '',
      descEn: j['desc_en'] as String? ?? '',
      inputs: (j['inputs'] as List? ?? [])
          .map((e) => Port.fromJson(e as Map<String, dynamic>))
          .toList(),
      outputs: (j['outputs'] as List? ?? [])
          .map((e) => Port.fromJson(e as Map<String, dynamic>))
          .toList(),
      params: (j['params'] as List? ?? [])
          .map((e) => Param.fromJson(e as Map<String, dynamic>))
          .toList(),
      boards: (j['boards'] as List? ?? []).map((e) => e as String).toList(),
      code: codeMap,
      sim: SimModel.fromJson(j['sim'] as Map<String, dynamic>? ?? {'type': 'passthrough'}),
      guide: BlockGuide.fromJson(j['guide'] as Map<String, dynamic>? ?? {}),
      sampleTime: (j['sample_time'] as num?)?.toDouble() ?? 0.01,
      isSource: j['is_source'] as bool? ?? false,
      safety: [
        for (final e in (j['safety'] as List?) ?? const [])
          SafetyNote(fa: (e as Map)['fa'] as String, en: e['en'] as String),
      ],
    );
  }

  Param? param(String name) => params.where((p) => p.name == name).firstOrNull;
  Port? output(String name) => outputs.where((p) => p.name == name).firstOrNull;
  Port? input(String name) => inputs.where((p) => p.name == name).firstOrNull;

  bool supportsBoard(String boardId) => boards.isEmpty || boards.contains(boardId);
  bool supportsLang(Lang lang) => code.containsKey(lang);

  /// A short, human readable name (used in logs / tests).
  String label(String locale) => locale == 'fa' ? nameFa : nameEn;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_fa': nameFa,
        'name_en': nameEn,
        'category': category,
        'desc_fa': descFa,
        'desc_en': descEn,
        'inputs': inputs
            .map((p) => {'name': p.name, 'label_fa': p.labelFa, 'label_en': p.labelEn, 'type': p.type.name, 'required': p.required})
            .toList(),
        'outputs': outputs
            .map((p) => {'name': p.name, 'label_fa': p.labelFa, 'label_en': p.labelEn, 'type': p.type.name})
            .toList(),
        'params': params
            .map((p) => {
                  'name': p.name,
                  'kind': p.kind,
                  'label_fa': p.labelFa,
                  'label_en': p.labelEn,
                  'default': p.defaultValue,
                  if (p.min != null) 'min': p.min,
                  if (p.max != null) 'max': p.max,
                  if (p.unit != null) 'unit': p.unit,
                  if (p.pinType != null) 'pin_type': p.pinType,
                })
            .toList(),
        'boards': boards,
        'code': code.map((k, v) => MapEntry(k.name, {
              if (v.includes != null) 'includes': v.includes,
              if (v.state != null) 'state': v.state,
              if (v.setup != null) 'setup': v.setup,
              if (v.loop != null) 'loop': v.loop,
              if (v.expr != null) 'expr': v.expr,
            })),
        'sim': {'type': sim.type, 'params': sim.params},
        'guide': {
          'fa': {
            'purpose': guide.fa.purpose,
            'inputs': guide.fa.inputs,
            'outputs': guide.fa.outputs,
            'params': guide.fa.params,
            'formula': guide.fa.formula,
            'wiring': guide.fa.wiring,
            'example': guide.fa.example,
            'errors': guide.fa.errors,
          },
          'en': {
            'purpose': guide.en.purpose,
            'inputs': guide.en.inputs,
            'outputs': guide.en.outputs,
            'params': guide.en.params,
            'formula': guide.en.formula,
            'wiring': guide.en.wiring,
            'example': guide.en.example,
            'errors': guide.en.errors,
          },
        },
        'sample_time': sampleTime,
        'is_source': isSource,
        'safety': [for (final n in safety) {'fa': n.fa, 'en': n.en}],
      };
}

/// Convenience: parse a definition from a JSON string.
BlockDefinition defFromJsonString(String s) =>
    BlockDefinition.fromJson(jsonDecode(s) as Map<String, dynamic>);
