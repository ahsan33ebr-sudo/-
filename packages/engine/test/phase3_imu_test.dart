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

  Project imu([Map<String, dynamic>? extra]) => mk([n('imu', 'imu_mpu6050', extra)]);

  group('MPU-6050 IMU over I2C (Wire.h)', () {
    test('values are read in g and °/s, quantised to the sensor LSB', () {
      final inputs = SimInputs(imu: {'ax': 0.5, 'ay': -0.25, 'az': 0.866, 'gx': 10.0, 'gy': -20.0, 'gz': 3.0});
      final s = Simulator.create(imu(), reg, uno, inputs: inputs);
      s.run(20);
      expect(s.valueOf('imu', 'ax') as double, closeTo(0.5, 1e-4));
      expect(s.valueOf('imu', 'ay') as double, closeTo(-0.25, 1e-4));
      expect(s.valueOf('imu', 'az') as double, closeTo(0.866, 1e-4));
      expect(s.valueOf('imu', 'gx') as double, closeTo(10.0, 0.02));
      expect(s.valueOf('imu', 'gy') as double, closeTo(-20.0, 0.02));
      expect(s.valueOf('imu', 'gz') as double, closeTo(3.0, 0.02));
      expect(s.valueOf('imu', 'ok') as bool, true);
    });

    test('readings are clamped to the 16-bit range of the chosen range', () {
      final inputs = SimInputs(imu: {'ax': 5.0});
      final s = Simulator.create(imu({'accel_g': 2}), reg, uno, inputs: inputs);
      s.run(20);
      expect(s.valueOf('imu', 'ax') as double, closeTo(32767 / 16384, 1e-9));
    });

    test('with a 4 g range the same reading is quantised to 1/8192 g', () {
      final inputs = SimInputs(imu: {'ax': 3.0});
      final s = Simulator.create(imu({'accel_g': 4}), reg, uno, inputs: inputs);
      s.run(20);
      expect(s.valueOf('imu', 'ax') as double, closeTo(3.0, 1 / 8192));
    });

    test('an I2C failure keeps the last good values and reports ok = false', () {
      final inputs = SimInputs(imu: {'ax': 0.4, 'az': 1.0});
      final s = Simulator.create(imu(), reg, uno, inputs: inputs);
      s.run(20);
      expect(s.valueOf('imu', 'ax') as double, closeTo(0.4, 1e-4));
      inputs.imuOk = false;
      inputs.imu['ax'] = -0.9;
      s.run(20);
      expect(s.valueOf('imu', 'ok') as bool, false);
      expect(s.valueOf('imu', 'ax') as double, closeTo(0.4, 1e-4));
    });

    test('integration: a resting IMU into Mahony gives roll and pitch of about 0', () {
      final inputs = SimInputs(imu: {'az': 1.0});
      final p = mk([
        n('imu', 'imu_mpu6050'),
        n('ahrs', 'mahony'),
      ], [
        w('imu', 'ax', 'ahrs', 'ax'),
        w('imu', 'ay', 'ahrs', 'ay'),
        w('imu', 'az', 'ahrs', 'az'),
        w('imu', 'gx', 'ahrs', 'gx'),
        w('imu', 'gy', 'ahrs', 'gy'),
        w('imu', 'gz', 'ahrs', 'gz'),
      ]);
      final s = Simulator.create(p, reg, uno, inputs: inputs);
      s.run(2000);
      expect((s.valueOf('ahrs', 'roll') as double).abs(), lessThan(0.5));
      expect((s.valueOf('ahrs', 'pitch') as double).abs(), lessThan(0.5));
    });

    test('validation: I2C address, accel range and gyro range', () {
      List<String> codes(Map<String, dynamic> p) => validate(imu(p), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'addr': 112}), contains('param_range'));
      expect(codes({'accel_g': 3}), contains('param_range'));
      expect(codes({'gyro_dps': 300}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code includes Wire.h, the sensor address, the wake-up and the range registers', () {
      final code = generateCpp(buildIR(imu({'addr': 104}), reg, uno));
      expect(code, contains('#include <Wire.h>'));
      expect(code, contains('Wire.beginTransmission(104);'));
      expect(code, contains('Wire.write(0x6B);'));
      expect(code, contains('Wire.write(0x3B);'));
      expect(code, contains('Wire.requestFrom((int)104, 14)'));
    });
  });
}
