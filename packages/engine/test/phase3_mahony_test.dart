import 'dart:io';
import 'dart:math' as math;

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

const _axes = ['ax', 'ay', 'az', 'gx', 'gy', 'gz'];

/// Six analog sources feeding the six inputs of the block.
List<Map<String, dynamic>> _sources() => [
      for (var i = 0; i < 6; i++) n('s_${_axes[i]}', 'analog_in', {'pin': i}),
    ];

List<Map<String, dynamic>> _wires() => [
      for (var i = 0; i < 6; i++) w('s_${_axes[i]}', 'value', 'm', _axes[i]),
    ];

/// Gravity direction in the body frame for a unit quaternion (same convention as the block).
List<double> _gravity(double q0, double q1, double q2, double q3) => [
      2.0 * (q1 * q3 - q0 * q2),
      2.0 * (q0 * q1 + q2 * q3),
      q0 * q0 - q1 * q1 - q2 * q2 + q3 * q3,
    ];

/// Half-angle quaternion for roll and pitch (yaw = 0), as the block's Euler formulas expect.
List<double> _quatFromRollPitch(double rollDeg, double pitchDeg) {
  final r = rollDeg * math.pi / 360, p = pitchDeg * math.pi / 360;
  return [math.cos(r) * math.cos(p), math.sin(r) * math.cos(p), math.cos(r) * math.sin(p), -math.sin(r) * math.sin(p)];
}

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  group('Mahony filter (roll and pitch)', () {
    test('gyro only: 90 deg/s about X for 1 s gives roll near 90 degrees and pitch near 0', () {
      final inputs = SimInputs(analog: {0: 0.0, 1: 0.0, 2: 0.0, 3: 90.0, 4: 0.0, 5: 0.0});
      final p = mk([..._sources(), n('m', 'mahony', {'kp': 0, 'ki': 0})], _wires());
      final s = sim(p, inputs: inputs);
      s.run(1000); // 100 samples of 10 ms
      final roll = (s.valueOf('m', 'roll') as double);
      final pitch = (s.valueOf('m', 'pitch') as double);
      expect(roll, closeTo(90.0, 1.0));
      expect(pitch, closeTo(0.0, 0.5));
    });

    test('accelerometer correction: a static tilt of roll 10 and pitch -20 is found after 30 s', () {
      final q = _quatFromRollPitch(10, -20);
      final g = _gravity(q[0], q[1], q[2], q[3]);
      final inputs = SimInputs(analog: {0: g[0], 1: g[1], 2: g[2], 3: 0.0, 4: 0.0, 5: 0.0});
      final p = mk([..._sources(), n('m', 'mahony', {'kp': 2, 'ki': 0})], _wires());
      final s = sim(p, inputs: inputs);
      s.run(30000);
      expect(s.valueOf('m', 'roll') as double, closeTo(10.0, 0.5));
      expect(s.valueOf('m', 'pitch') as double, closeTo(-20.0, 0.5));
    });

    test('with zero acceleration the correction is skipped and the output is the gyro integral only', () {
      final inputs = SimInputs(analog: {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 45.0, 5: 0.0});
      final p = mk([..._sources(), n('m', 'mahony', {'kp': 2, 'ki': 0})], _wires());
      final s = sim(p, inputs: inputs);
      s.run(1000);
      expect(s.valueOf('m', 'pitch') as double, closeTo(45.0, 1.0));
    });

    test('generated code has the quaternion state and both outputs', () {
      final code = generateCpp(buildIR(mk([n('m', 'mahony', {'kp': 2, 'ki': 0})]), reg, uno));
      expect(code, contains('float m_q[4] = {1.0, 0.0, 0.0, 0.0};'));
      expect(code, contains('float m_ib[3] = {0.0, 0.0, 0.0};'));
      expect(code, contains('asin('));
    });
  });
}
