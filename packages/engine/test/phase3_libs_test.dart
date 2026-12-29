import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BlockRegistry loadRegistry() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() => BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));

Project mk(List<Map<String, dynamic>> nodes) => Project.fromJson({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': nodes,
      'wires': <Map<String, dynamic>>[],
    });

Map<String, dynamic> n(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  group('DHT sensor (DHT sensor library)', () {
    test('DHT22 reads in 0.1 steps and the values are shown', () {
      final inputs = SimInputs(dht: {'t': 23.44, 'h': 45.67});
      final s = Simulator.create(mk([n('dh', 'dht_sensor', {'pin': 4, 'type': 22})]), reg, uno, inputs: inputs);
      s.run(10);
      expect(s.valueOf('dh', 'temp') as double, closeTo(23.4, 1e-9));
      expect(s.valueOf('dh', 'hum') as double, closeTo(45.7, 1e-9));
      expect(s.valueOf('dh', 'ok') as bool, true);
    });

    test('DHT11 reads whole degrees and whole percent', () {
      final inputs = SimInputs(dht: {'t': 23.4, 'h': 45.6});
      final s = Simulator.create(mk([n('dh', 'dht_sensor', {'pin': 4, 'type': 11})]), reg, uno, inputs: inputs);
      s.run(10);
      expect(s.valueOf('dh', 'temp') as double, 23.0);
      expect(s.valueOf('dh', 'hum') as double, 46.0);
    });

    test('a failed read keeps the last values and reports ok = false', () {
      final inputs = SimInputs(dht: {'t': 20.0, 'h': 40.0});
      final s = Simulator.create(mk([n('dh', 'dht_sensor', {'pin': 4, 'type': 22})]), reg, uno, inputs: inputs);
      s.run(10);
      inputs.dhtOk = false;
      inputs.dht['t'] = 99.0;
      s.run(2100);
      expect(s.valueOf('dh', 'ok') as bool, false);
      expect(s.valueOf('dh', 'temp') as double, closeTo(20.0, 1e-9));
    });

    test('validation: sensor type and period of at least 2 s', () {
      List<String> codes(Map<String, dynamic> p) =>
          validate(mk([n('dh', 'dht_sensor', p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'type': 12}), contains('param_range'));
      expect(codes({'sample_time': 1.0}), contains('param_range'));
      expect(codes({'type': 22, 'sample_time': 2}), isEmpty);
    });

    test('generated code includes DHT.h and the sensor object with the type', () {
      final code = generateCpp(buildIR(mk([n('dh', 'dht_sensor', {'pin': 4, 'type': 22})]), reg, uno));
      expect(code, contains('#include <DHT.h>'));
      expect(code, contains('DHT dh_dht(4, 22);'));
      expect(code, contains('isnan(t_)'));
    });
  });

  group('NeoPixel (Adafruit NeoPixel library)', () {
    test('one pixel gets the colour, the others stay off, and values are clipped to 0..255', () {
      final s = Simulator.create(
        mk([n('np', 'neopixel', {'pin': 6, 'count': 8, 'index': 2, 'r_default': 255, 'g_default': 128, 'b_default': 0})]),
        reg, uno);
      s.run(5);
      expect(s.pixelColor('np', 2), [255, 128, 0]);
      expect(s.pixelColor('np', 3), [0, 0, 0]);
      final s2 = Simulator.create(
        mk([n('np', 'neopixel', {'pin': 6, 'count': 4, 'index': 0, 'r_default': 300, 'g_default': -5, 'b_default': 12.6})]),
        reg, uno);
      s2.run(5);
      expect(s2.pixelColor('np', 0), [255, 0, 13]);
    });

    test('validation: count from 1 to 60 and index inside the strip', () {
      List<String> codes(Map<String, dynamic> p) =>
          validate(mk([n('np', 'neopixel', p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'count': 0}), contains('param_range'));
      expect(codes({'count': 8, 'index': 8}), contains('param_range'));
      expect(codes({'count': 8, 'index': 7}), isEmpty);
    });

    test('generated code creates the strip object with GRB 800 kHz and sets the pixel', () {
      final code = generateCpp(buildIR(mk([n('np', 'neopixel', {'pin': 6, 'count': 8, 'index': 2})]), reg, uno));
      expect(code, contains('#include <Adafruit_NeoPixel.h>'));
      expect(code, contains('Adafruit_NeoPixel np_px(8, 6, NEO_GRB + NEO_KHZ800);'));
      expect(code, contains('np_px.setPixelColor(2,'));
    });
  });

  group('OLED 128x64 (SSD1306, Adafruit library)', () {
    test('label and value are written on the row, cut at the screen width', () {
      final s = Simulator.create(mk([n('oled', 'oled_text', {'row': 0, 'col': 0, 'label': 'V: ', 'decimals': 2, 'value_default': 3.3})]), reg, uno);
      s.run(5);
      expect(s.displayText['oled'], 'V: 3.30');
      final long = Simulator.create(mk([n('oled', 'oled_text', {'row': 1, 'col': 4, 'label': 'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'decimals': 0, 'value_default': 0})]), reg, uno);
      long.run(5);
      expect(long.displayText['oled']!.length, 4 + 21 - 4);
      expect(long.displayText['oled']!.startsWith('    ABCDEFGHIJKLMNOPQ'), true);
    });

    test('validation: I2C address, row and column', () {
      List<String> codes(Map<String, dynamic> p) =>
          validate(mk([n('oled', 'oled_text', p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'addr': 112}), contains('param_range'));
      expect(codes({'row': 8}), contains('param_range'));
      expect(codes({'col': 21}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code initialises the SSD1306 and draws the line', () {
      final code = generateCpp(buildIR(mk([n('oled', 'oled_text', {'row': 1, 'col': 0})]), reg, uno));
      expect(code, contains('#include <Adafruit_SSD1306.h>'));
      expect(code, contains('Adafruit_SSD1306 oled_disp(128, 64, &Wire, -1);'));
      expect(code, contains('oled_disp.begin(SSD1306_SWITCHCAPVCC, 60);'));
      expect(code, contains('oled_disp.display();'));
    });
  });

  group('TFT 128x160 (ST7735, Adafruit library)', () {
    test('label and value are written on the row, cut at 10 characters', () {
      final s = Simulator.create(mk([n('tft', 'tft_text', {'row': 0, 'col': 0, 'label': 'T=', 'decimals': 1, 'value_default': 25})]), reg, uno);
      s.run(5);
      expect(s.displayText['tft'], 'T=25.0');
      final long = Simulator.create(mk([n('tft', 'tft_text', {'row': 2, 'col': 0, 'label': 'ABCDEFGHIJKLMNOP', 'decimals': 0, 'value_default': 0})]), reg, uno);
      long.run(5);
      expect(long.displayText['tft']!.length, 10);
    });

    test('validation: row and column ranges', () {
      List<String> codes(Map<String, dynamic> p) =>
          validate(mk([n('tft', 'tft_text', p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'row': 10}), contains('param_range'));
      expect(codes({'col': 10}), contains('param_range'));
      expect(codes({'row': 9, 'col': 9}), isEmpty);
    });

    test('generated code initialises the ST7735 with its pins and sets the text wrap off', () {
      final code = generateCpp(buildIR(mk([n('tft', 'tft_text', {'cs': 10, 'dc': 9, 'rst': 8})]), reg, uno));
      expect(code, contains('#include <Adafruit_ST7735.h>'));
      expect(code, contains('Adafruit_ST7735 tft_tft(10, 9, 8);'));
      expect(code, contains('tft_tft.initR(INITR_BLACKTAB);'));
      expect(code, contains('tft_tft.setTextWrap(false);'));
    });
  });
}
