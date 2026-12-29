/// Board package description: pin map, limits, upload method.
library;

import 'model.dart';

class BoardPin {
  /// Physical name, unique per board (e.g. "D13", "A0"). Used for duplicate-pin checks.
  final String name;

  /// Value written into generated code for this pin (e.g. 13 for D13, 0 for A0).
  final int code;
  final Set<PinKind> kinds;
  BoardPin({required this.name, required this.code, required this.kinds});
  factory BoardPin.fromJson(Map<String, dynamic> j) => BoardPin(
        name: j['name'] as String,
        code: (j['code'] as num).toInt(),
        kinds: (j['kinds'] as List).map((e) => PinKindX.fromJson(e as String)).toSet(),
      );
}

class BoardDef {
  final String id;
  final String nameFa;
  final String nameEn;
  final String family;
  final String mcu;
  final double voltage;
  /// Null for boards without on-chip program flash (SBCs run from an SD card).
  final int? flashBytes;
  final int? ramBytes;
  /// Null when the board has no user LED on a GPIO pin.
  final int? ledPin;
  final List<BoardPin> pins;
  final String uploadMethod;
  final String uploadTool;
  final bool phoneUploadable;
  final String phoneNoteFa;
  final String phoneNoteEn;
  /// Arduino CLI board name. Null for runtimes that have no compile step (Python on SBCs).
  final String? fqbn;
  /// Free-text memory note for boards whose RAM depends on the model, e.g. the Raspberry Pi.
  final String? memoryNote;
  /// Persian note shown next to RAM/flash when a board has no fixed RAM figure.
  final String? memoryNoteFa;

  BoardDef({
    required this.id,
    required this.nameFa,
    required this.nameEn,
    required this.family,
    required this.mcu,
    required this.voltage,
    required this.flashBytes,
    required this.ramBytes,
    required this.ledPin,
    required this.pins,
    required this.uploadMethod,
    required this.uploadTool,
    required this.phoneUploadable,
    required this.phoneNoteFa,
    required this.phoneNoteEn,
    required this.fqbn,
    this.memoryNote,
    this.memoryNoteFa,
  });

  factory BoardDef.fromJson(Map<String, dynamic> j) {
    final upload = j['upload'] as Map<String, dynamic>;
    return BoardDef(
      id: j['id'] as String,
      nameFa: j['name_fa'] as String,
      nameEn: j['name_en'] as String,
      family: j['family'] as String,
      mcu: j['mcu'] as String,
      voltage: (j['voltage'] as num).toDouble(),
      flashBytes: (j['flash_bytes'] as num?)?.toInt(),
      ramBytes: (j['ram_bytes'] as num?)?.toInt(),
      ledPin: (j['led_pin'] as num?)?.toInt(),
      pins: (j['pins'] as List).map((e) => BoardPin.fromJson(e as Map<String, dynamic>)).toList(),
      uploadMethod: upload['method'] as String,
      uploadTool: upload['tool'] as String,
      phoneUploadable: upload['phone_uploadable'] as bool,
      phoneNoteFa: upload['phone_note_fa'] as String,
      phoneNoteEn: upload['phone_note_en'] as String,
      fqbn: (j['compiler'] as Map<String, dynamic>)['fqbn'] as String?,
      memoryNote: j['memory_note_en'] as String?,
      memoryNoteFa: j['memory_note_fa'] as String?,
    );
  }

  /// Returns the board pin matching [code] for the given capability, or null.
  BoardPin? findPin(PinKind kind, int code) {
    for (final p in pins) {
      if (p.code == code && p.kinds.contains(kind)) return p;
    }
    return null;
  }
}
