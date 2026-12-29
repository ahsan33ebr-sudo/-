import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BlockRegistry loadRegistry() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() => BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));

Project mk(List<Map<String, dynamic>> nodes, [List<Map<String, dynamic>> wires = const []]) => Project.fromJson({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': nodes,
      'wires': wires,
    });

Map<String, dynamic> n(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> w(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  // Hold duty with V = 12, R = 48 and I_hold = 0.1 A is 0.4. Pull-in lasts 200 ms, the limit is 2000 ms.
  Map<String, dynamic> sol([Map<String, dynamic>? extra]) => {
        'drv_pin': 9, 'supply_v': 12, 'coil_r': 48, 'hold_current': 0.1,
        'pull_ms': 200, 'max_on_ms': 2000, 'on_default': true,
        ...?extra,
      };

  group('solenoid driver (PWM, pull-in, hold, cut-off)', () {
    test('full duty during pull-in, then the hold duty 0.4', () {
      final s = Simulator.create(mk([n('sol', 'solenoid_pwm', sol())]), reg, uno);
      s.run(100);
      expect(s.valueOf('sol', 'duty') as double, closeTo(1.0, 1e-9));
      expect(s.pwmDuty[9], closeTo(100.0, 1e-9));
      s.run(300);
      expect(s.valueOf('sol', 'duty') as double, closeTo(0.4, 1e-9));
      expect(s.pwmDuty[9], closeTo(40.0, 1e-9));
      expect(s.valueOf('sol', 'tripped') as bool, false);
    });

    test('the safety cut-off switches the output off after max_on_ms and latches until the input goes low', () {
      final inputs = SimInputs(digital: {2: true});
      final p = mk([
        n('btn', 'digital_in', {'pin': 2}),
        n('sol', 'solenoid_pwm', sol({'on_default': false})),
      ], [w('btn', 'value', 'sol', 'on')]);
      final s = Simulator.create(p, reg, uno, inputs: inputs);
      s.run(2500);
      expect(s.valueOf('sol', 'tripped') as bool, true);
      expect(s.valueOf('sol', 'duty') as double, 0.0);
      expect(s.pwmDuty[9], 0.0);
      // input still high: stays cut off
      s.run(500);
      expect(s.valueOf('sol', 'tripped') as bool, true);
      // input released: reset
      inputs.digital[2] = false;
      s.run(10);
      expect(s.valueOf('sol', 'tripped') as bool, false);
      expect(s.valueOf('sol', 'duty') as double, 0.0);
    });

    test('a new energise after release pulls in again at full duty', () {
      final inputs = SimInputs(digital: {2: true});
      final p = mk([
        n('btn', 'digital_in', {'pin': 2}),
        n('sol', 'solenoid_pwm', sol({'on_default': false})),
      ], [w('btn', 'value', 'sol', 'on')]);
      final s = Simulator.create(p, reg, uno, inputs: inputs);
      s.run(1000);
      expect(s.valueOf('sol', 'duty') as double, closeTo(0.4, 1e-9));
      inputs.digital[2] = false;
      s.run(10);
      inputs.digital[2] = true;
      s.run(50);
      expect(s.valueOf('sol', 'duty') as double, closeTo(1.0, 1e-9));
    });

    test('validation: hold current needing more than the supply, and max_on_ms not above pull_ms', () {
      List<String> codes(Map<String, dynamic> extra) =>
          validate(mk([n('sol', 'solenoid_pwm', sol(extra))]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'hold_current': 0.3}), contains('param_range')); // 0.3 · 48 = 14.4 > 12
      expect(codes({'max_on_ms': 100, 'pull_ms': 200}), contains('param_range'));
      expect(codes({'supply_v': 0}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code uses analogWrite on the driver pin and the cut-off latch', () {
      final code = generateCpp(buildIR(mk([n('sol', 'solenoid_pwm', sol())]), reg, uno));
      expect(code, contains('pinMode(9, OUTPUT);'));
      expect(code, contains('analogWrite(9, (int)(d_ * 255.0 + 0.5));'));
      expect(code, contains('if (el_ > 2000.0)'));
      expect(code, contains('el_ < 200.0'));
    });
  });
}
