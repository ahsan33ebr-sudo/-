/// In-app simulator (Phase 2). Runs the same project graph the code generator
/// uses, in fixed time steps, so the virtual LED / PWM / scope values follow
/// the generated firmware's behaviour (with the sampling guards ignored: every
/// block is evaluated once per step).
library;

import 'dart:math' as math;

import 'board.dart';
import 'graph.dart';
import 'expr.dart';
import 'listparam.dart';
import 'model.dart';
import 'registry.dart';
import 'validator.dart';

/// Virtual hardware inputs set by the user in the simulator.
class SimInputs {
  /// Digital pin levels (true = HIGH). Pins not listed read LOW (or HIGH with pull-up).
  final Map<int, bool> digital;

  /// Analog pin readings as ADC counts 0..1023. Pins not listed read 0.
  final Map<int, double> analog;

  /// Distance in cm seen by an ultrasonic sensor, keyed by its Echo pin.
  /// A pin not listed gives no echo (-1).
  final Map<int, double> distance;

  /// IMU readings: ax, ay, az in g; gx, gy, gz in °/s. Keys not listed read 0 (az reads 0; set it to 1 for flat).
  final Map<String, double> imu;

  /// False simulates an I2C failure: the IMU block keeps its last values and reports ok = false.
  bool imuOk;

  /// DHT readings: t in °C, h in %RH. Keys not listed read 25 °C and 50 %RH.
  final Map<String, double> dht;

  /// False simulates a failed DHT read (NaN from the library).
  bool dhtOk;

  SimInputs({Map<int, bool>? digital, Map<int, double>? analog, Map<int, double>? distance, Map<String, double>? imu, this.imuOk = true, Map<String, double>? dht, this.dhtOk = true})
      : digital = digital ?? {},
        analog = analog ?? {},
        distance = distance ?? {},
        imu = imu ?? {},
        dht = dht ?? {};
}

/// One recorded sample of a block output.
class ScopeSample {
  final int timeMs;
  final double value; // booleans are stored as 0 / 1
  const ScopeSample(this.timeMs, this.value);
}

/// Simulator error (invalid project, unsupported block behaviour).
class SimulationError implements Exception {
  final String message;
  SimulationError(this.message);
  @override
  String toString() => 'SimulationError: $message';
}

/// Discrete-time simulator for a validated project.
class Simulator {
  Simulator._(this.project, this.registry, this.board, this.inputs, this._order, this.scopeCapacity)
      : _lang = project.lang;

  final Project project;
  final BlockRegistry registry;
  final BoardDef board;
  final SimInputs inputs;
  final Lang _lang;
  final List<Node> _order;

  /// Simulated time in ms.
  int timeMs = 0;

  /// Latest value of each node output: nodeId -> port -> value (bool or double).
  final Map<String, Map<String, Object>> outputs = {};
  /// Link values for multi-board projects: channel -> last value sent (sender) or delivered (receiver).
  final Map<String, Object> linkOut = {};
  final Map<String, Object> linkIn = {};

  /// Virtual LED / digital output levels by pin.
  final Map<int, bool> pinLevels = {};

  /// Virtual PWM duty (0..100) by pin.
  final Map<int, double> pwmDuty = {};
  final Map<int, double> toneHz = {};
  final Map<String, int> stepPos = {};
  final Map<String, int> stepPh = {};

  /// Servo angle (0..180) by pin.
  final Map<int, double> servoAngle = {};

  /// Scope recordings: "nodeId.port" -> samples.
  final Map<String, List<ScopeSample>> scope = {};

  /// Maximum samples kept per scope channel (older samples are dropped).
  final int scopeCapacity;

  // Per-node internal state.
  final Map<String, _ClockState> _clock = {};
  final Map<String, int> _timerStart = {};
  final Map<String, bool> _timerRun = {};
  final Map<String, int> _lastRun = {};
  final Map<String, List<double>> _maBuf = {};
  final Map<String, double> _lpY = {};
  final Map<String, double> _pkHeld = {};
  final Map<String, List<double>> _rmsBuf = {};
  final Map<String, int> _rmsIdx = {};
  final Map<String, double> _rmsSum = {};
  final Map<String, bool> _edgePrev = {};
  final Map<String, List<double>> _medBuf = {};
  final Map<String, int> _medIdx = {};
  final Map<String, bool> _zcPrev = {};
  final Map<String, List<double>> _iirS = {};
  final Map<String, List<double>> _firX = {};
  final Map<String, int> _noiseState = {};
  final Map<String, List<double>> _wsBuf = {};
  final Map<String, int> _wsIdx = {};
  final Map<String, List<double>> _fpCoef = {};
  final Map<String, List<double>> _lrBuf = {};
  final Map<String, List<double>> _kfS = {};
  final Map<String, List<double>> _dbS = {}; // [stable, candidate, since_ms]
  final Map<String, List<double>> _intS = {}; // [y, xprev, started]
  final Map<String, List<double>> _rlS = {}; // [y, initialised]
  final Map<String, double> _udS = {};
  final Map<String, List<double>> _ptS = {}; // [prev, press_start, release_time, pending]
  final Map<String, List<double>> _dvS = {}; // [xprev, filtered derivative, initialised]
  final Map<String, List<double>> _ssS = {}; // [s1, s2]
  final Map<String, List<double>> _ssNS = {}; // N states
  final Map<String, List<double>> _tfCoef = {}; // [b0, b1, b2, a1, a2]
  final Map<String, List<double>> _tfS = {}; // [x1, x2, y1, y2]
  final Map<String, int> _lrIdx = {};
  final Map<String, List<double>> _cntS = {}; // counter: [prev, n]
  final Map<String, List<double>> _shS = {}; // sample & hold: [prev, held]
  final Map<String, List<double>> _xS = {}; // state of the v5 blocks (see _newBlock)
  final Map<String, List<double>> _fpState = {};
  final Map<String, int> _maIdx = {};
  final Map<String, double> _maSum = {};
  final Map<String, double> _pidI = {};
  final Map<String, double> _pidPrev = {};

  /// Builds a simulator. Throws [SimulationError] if the project does not validate
  /// or has an algebraic loop.
  factory Simulator.create(
    Project project,
    BlockRegistry registry,
    BoardDef board, {
    SimInputs? inputs,
    int scopeCapacity = 2000,
    bool allowMultiBoardLinks = false,
  }) {
    final v = validate(project, registry, board, allowMultiBoardLinks: allowMultiBoardLinks);
    if (!v.ok) {
      throw SimulationError(v.errors.map((d) => d.messageEn).join('; '));
    }
    final topo = topoSort(project);
    if (topo.cyclic.isNotEmpty) {
      throw SimulationError('algebraic loop: ${topo.cyclic.join(', ')}');
    }
    final sim = Simulator._(project, registry, board, inputs ?? SimInputs(), topo.order, scopeCapacity);
    return sim;
  }

  /// Advances the simulation by [dtMs] milliseconds (default 1 ms).
  void step([int dtMs = 1]) {
    timeMs += dtMs;
    for (final node in _order) {
      final def = registry.get(node.block)!;
      final Map<String, Object> vals;
      if (def.sim.type == 'control' && !_sampleDue(node, def)) {
        vals = outputs[node.id] ?? {};
      } else {
        vals = _evaluate(node, def, dtMs);
      }
      outputs[node.id] = vals;
      for (final e in vals.entries) {
        final v = e.value;
        if (v is bool || v is num) {
          final key = '${node.id}.${e.key}';
          final list = scope.putIfAbsent(key, () => []);
          list.add(ScopeSample(timeMs, v is bool ? (v ? 1 : 0) : (v as num).toDouble()));
          if (list.length > scopeCapacity) list.removeAt(0);
        }
      }
    }
  }

  /// Runs [ms] milliseconds in 1 ms steps.
  void run(int ms) {
    for (var i = 0; i < ms; i++) {
      step(1);
    }
  }

  /// Value of a node output, or null if unknown.
  Object? valueOf(String nodeId, String port) => outputs[nodeId]?[port];

  // ---- evaluation -------------------------------------------------------

  Object? _input(Node node, BlockDefinition def, String port, Object? fallback) {
    for (final w in project.wires) {
      if (w.toNode == node.id && w.toPort == port) {
        final src = outputs[w.fromNode];
        final v = src?[w.fromPort];
        if (v != null) return v;
        return fallback;
      }
    }
    return fallback;
  }

  double _num(Object? v, double fallback) {
    if (v == null) return fallback;
    if (v is bool) return v ? 1 : 0;
    return (v as num).toDouble();
  }

  bool _bool(Object? v) => v is bool ? v : (v is num && v != 0);

  dynamic _param(Node node, BlockDefinition def, String name) {
    if (node.params.containsKey(name)) return node.params[name];
    for (final p in def.params) {
      if (p.name == name) return p.defaultValue;
    }
    return null;
  }

  double _pNum(Node node, BlockDefinition def, String name) =>
      (_param(node, def, name) as num).toDouble();

  Map<String, Object> _evaluate(Node node, BlockDefinition def, int dtMs) {
    final sim = def.sim;
    switch (sim.type) {
      case 'clock':
        return {'state': _clockOutput(node, def, dtMs)};

      case 'constant':
        return {'value': _pNum(node, def, 'value')};

      case 'text_const':
        return {'value': (_param(node, def, 'text') ?? '').toString()};

      case 'text_equals':
        final text = _input(node, def, 'a', '')?.toString() ?? '';
        return {'out': text == (_param(node, def, 'value') ?? '').toString()};

      case 'link':
        // Multi-board link (see multiboard.dart). A sender publishes its input to linkOut;
        // a receiver reads what the other board published, delivered in linkIn by the runner.
        final ch = (node.params['channel'] ?? def.param('channel')?.defaultValue).toString();
        if (sim.params['role'] == 'tx') {
          linkOut[ch] = _input(node, def, 'in', sim.params['kind'] == 'str' ? '' : 0.0) ?? (sim.params['kind'] == 'str' ? '' : 0.0);
          return {};
        }
        final fallback = sim.params['kind'] == 'str' ? '' : 0.0;
        return {'value': linkIn[ch] ?? fallback};

      case 'io':
        final dir = sim.params['dir'];
        final mode = sim.params['mode'];
        if (dir == 'out' && mode == 'pwm') {
          final pin = _pNum(node, def, 'pin').toInt();
          final d = _num(_input(node, def, 'duty', _pNum(node, def, 'duty_default')), 0)
              .clamp(0.0, 100.0)
              .toDouble();
          pwmDuty[pin] = d;
          return {};
        }
        if (dir == 'out') {
          final pin = _pNum(node, def, 'pin').toInt();
          final v = _bool(_input(node, def, 'value', false));
          pinLevels[pin] = v;
          return {};
        }
        if (mode == 'digital') {
          final pin = _pNum(node, def, 'pin').toInt();
          final pull = _param(node, def, 'pull') as String? ?? 'none';
          final level = inputs.digital[pin] ?? (pull == 'up');
          return {'value': level};
        }
        if (mode == 'analog') {
          final pin = _pNum(node, def, 'pin').toInt();
          return {'value': (inputs.analog[pin] ?? 0).clamp(0.0, 1023.0).toDouble()};
        }
        throw SimulationError('unsupported io block ${def.id}');

      case 'sensor':
        if (def.id == 'ultrasonic') {
          final echo = _pNum(node, def, 'echo_pin').toInt();
          final cm = inputs.distance[echo];
          return {'distance': cm ?? -1.0};
        }
        if (def.id == 'ldr' || def.id == 'ntc') {
          final pin = _pNum(node, def, 'pin').toInt();
          final counts = inputs.analog[pin] ?? 511.5; // 511.5 = mid-scale when no reading is set
          final ref = _param(node, def, 'reference') as String? ?? '5V';
          final vr = ref == '1.1V' ? 1.1 : 5.0;
          var v = counts.clamp(0.0, 1023.0) * vr / 1023.0;
          v = v.clamp(0.01, vr - 0.01);
          final r = _pNum(node, def, 'rfix') * v / (vr - v);
          if (def.id == 'ldr') {
            final lux = math.pow(10.0, 1.0 - (math.log(math.max(r, 1.0)) / math.ln10 - math.log(_pNum(node, def, 'rl10')) / math.ln10) / _pNum(node, def, 'gamma'));
            return {'lux': lux.toDouble()};
          }
          final tk = 1.0 / (1.0 / 298.15 + math.log(math.max(r, 1.0) / _pNum(node, def, 'r0')) / _pNum(node, def, 'beta'));
          return {'celsius': tk - 273.15};
        }
        if (def.id != 'lm35') throw SimulationError('unsupported sensor ${def.id}');
        final pin = _pNum(node, def, 'pin').toInt();
        final counts = inputs.analog[pin];
        if (counts != null) {
          final ref = _param(node, def, 'reference') as String? ?? '5V';
          final volts = ref == '1.1V' ? 1.1 : 5.0;
          return {'celsius': counts.clamp(0.0, 1023.0) * volts / 1023.0 * 100.0};
        }
        return {'celsius': (def.sim.params['celsius'] as num).toDouble()};

      case 'math':
        if (def.id == 'comparison') return {'out': compare(node, def)};
        return {'out': _math(node, def)};

      case 'logic':
        final cond = _bool(_input(node, def, 'cond', false));
        final t = _num(_input(node, def, 'then', _pNum(node, def, 'then_default')), 0);
        final e = _num(_input(node, def, 'else', _pNum(node, def, 'else_default')), 0);
        return {'out': cond ? t : e};

      case 'timer':
        final inVal = _bool(_input(node, def, 'in', false));
        final delaySec = _pNum(node, def, 'delay');
        if (inVal) {
          if (_timerRun[node.id] != true) {
            _timerRun[node.id] = true;
            _timerStart[node.id] = timeMs;
          }
          final elapsed = timeMs - (_timerStart[node.id] ?? timeMs);
          return {'q': elapsed >= (delaySec * 1000).toInt()};
        }
        _timerRun[node.id] = false;
        return {'q': false};

      case 'actuator':
        if (def.id == 'servo') {
          final pin = _pNum(node, def, 'pin').toInt();
          final angle = _num(_input(node, def, 'angle', _pNum(node, def, 'angle_default')), 90);
          servoAngle[pin] = angle.clamp(0.0, 180.0).toDouble();
          return {};
        }
        if (def.id == 'relay') {
          final pin = _pNum(node, def, 'pin').toInt();
          final on = _bool(_input(node, def, 'on', _param(node, def, 'on_default') as bool? ?? false));
          final activeHigh = (_param(node, def, 'active') as String? ?? 'high') == 'high';
          pinLevels[pin] = activeHigh ? on : !on;
          return {};
        }
        if (def.id == 'dc_motor') {
          final pwm = _pNum(node, def, 'pwm_pin').toInt();
          final dir = _pNum(node, def, 'dir_pin').toInt();
          final speed = _num(_input(node, def, 'speed', _pNum(node, def, 'speed_default')), 0)
              .clamp(0.0, 100.0)
              .toDouble();
          final fwd = _bool(_input(node, def, 'forward', _param(node, def, 'forward_default') as bool? ?? true));
          pwmDuty[pwm] = speed;
          pinLevels[dir] = fwd;
          return {};
        }
        if (def.id == 'rgb_led') {
          for (final c in ['r', 'g', 'b']) {
            final pin = _pNum(node, def, '${c}_pin').toInt();
            final v = _num(_input(node, def, c, _pNum(node, def, '${c}_default')), 0).clamp(0.0, 255.0);
            pwmDuty[pin] = v * 100.0 / 255.0;
          }
          return {};
        }
        if (def.id == 'lcd_num') {
          final col = _pNum(node, def, 'col').toInt().clamp(0, 15);
          final row = _pNum(node, def, 'row').toInt().clamp(0, 1);
          final dec = _pNum(node, def, 'decimals').toInt().clamp(0, 3);
          final v = _num(_input(node, def, 'value', _pNum(node, def, 'value_default')), 0);
          final label = _param(node, def, 'label') as String? ?? '';
          final width = 16 - col;
          var s = '$label${v.toStringAsFixed(dec)}';
          if (s.length > width) s = s.substring(0, width);
          final rows = _lcdRows.putIfAbsent(node.id, () => [' ' * 16, ' ' * 16]);
          rows[row] = (' ' * col + s).padRight(16).substring(0, 16);
          return {};
        }
        if (def.id == 'buzzer_melody') {
          final pin = _pNum(node, def, 'pin').toInt();
          final play = _bool(_input(node, def, 'play', _param(node, def, 'play_default') as bool? ?? false));
          final notes = parseList(_param(node, def, 'notes')) ?? const <double>[];
          final durs = parseList(_param(node, def, 'durations')) ?? const <double>[];
          final count = notes.length < durs.length ? notes.length : durs.length;
          final repeat = _param(node, def, 'repeat') as bool? ?? false;
          final st = _bzS.putIfAbsent(node.id, () => [-1.0, 0.0, 0.0]); // index (-1 idle), start ms, previous play
          final now = timeMs.toDouble();
          if (play && st[2] == 0.0) {
            st[0] = 0.0;
            st[1] = now;
          }
          st[2] = play ? 1.0 : 0.0;
          if (st[0] >= 0 && count > 0 && now - st[1] >= durs[st[0].toInt()]) {
            st[0] += 1;
            st[1] = now;
            if (st[0].toInt() >= count) st[0] = repeat ? 0.0 : -1.0;
          }
          final idx = st[0].toInt();
          final playing = st[0] >= 0 && count > 0;
          toneHz[pin] = playing && notes[idx] > 0 ? notes[idx] : 0.0;
          return {'playing': playing};
        }
        if (def.id == 'solenoid_pwm') return _solenoid(node, def);
        if (def.id == 'esc_servo') return _esc(node, def);
        if (def.id == 'neopixel') return _neo(node, def);
        if (def.id == 'buzzer') {
          final pin = _pNum(node, def, 'pin').toInt();
          final on = _bool(_input(node, def, 'on', _param(node, def, 'on_default') as bool? ?? false));
          toneHz[pin] = on ? _pNum(node, def, 'frequency') : 0.0;
          return {};
        }
        if (def.id == 'seven_seg') {
          const table = [0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F];
          final d = (_num(_input(node, def, 'digit', _pNum(node, def, 'digit_default')), 0) + 0.5).floor();
          final m = (d >= 0 && d <= 9) ? table[d] : 0;
          const segs = ['a', 'b', 'c', 'd', 'e', 'f', 'g'];
          for (var i = 0; i < 7; i++) {
            pinLevels[_pNum(node, def, 'seg_${segs[i]}').toInt()] = ((m >> i) & 1) == 1;
          }
          return {};
        }
        if (def.id == 'stepper') {
          const phases = [
            [1, 0, 0, 0], [1, 1, 0, 0], [0, 1, 0, 0], [0, 1, 1, 0],
            [0, 0, 1, 0], [0, 0, 1, 1], [0, 0, 0, 1], [1, 0, 0, 1],
          ];
          final target = (_num(_input(node, def, 'target', _pNum(node, def, 'target_default')), 0) + 0.5).floor();
          final pos = stepPos[node.id] ?? 0;
          var ph = stepPh[node.id] ?? 0;
          var np = pos;
          // Same timer as the generated code: one half-step per sample_time.
          if (target != pos && _sampleDue(node, def)) {
            final dir = target > pos ? 1 : -1;
            np = pos + dir;
            ph = (ph + dir + 8) % 8;
            final pins = ['in1', 'in2', 'in3', 'in4'];
            for (var i = 0; i < 4; i++) {
              pinLevels[_pNum(node, def, pins[i]).toInt()] = phases[ph][i] == 1;
            }
          }
          stepPos[node.id] = np;
          stepPh[node.id] = ph;
          return {'pos': np.toDouble()};
        }
        throw SimulationError('unsupported actuator ${def.id}');

      case 'control':
        if (def.id == 'hysteresis') return {'out': _hysteresis(node, def)};
        if (def.id == 'pid') return {'out': _pid(node, def)};
        if (def.id == 'moving_average') return {'out': _movingAverage(node, def)};
        if (def.id == 'low_pass') return {'out': _lowPass(node, def)};
        if (def.id == 'wave_gen') return {'out': _wave(node, def)};
        if (def.id == 'edge_detector') return {'out': _edge(node, def)};
        if (def.id == 'rms') return {'out': _rms(node, def)};
        if (def.id == 'peak_hold') return {'out': _peakHold(node, def)};
        if (def.id == 'deadband') return {'out': _deadband(node, def)};
        if (def.id == 'median') return {'out': _median(node, def)};
        if (def.id == 'zero_cross') return {'out': _zeroCross(node, def)};
        if (def.id == 'pi') return {'out': _pi(node, def)};
        if (def.id == 'iir') return {'out': _iir(node, def)};
        if (def.id == 'fir') return {'out': _fir(node, def)};
        if (def.id == 'window_stats') return {'out': _windowStats(node, def)};
        if (def.id == 'filter_preset') return {'out': _filterPreset(node, def)};
        if (def.id == 'linreg') return {'out': _linreg(node, def)};
        if (def.id == 'interp') return {'out': _interp(node, def)};
        if (def.id == 'lookup_table') return {'out': _lookup(node, def)};
        if (def.id == 'state_space_n') return {'out': _ssN(node, def)};
        if (def.id == 'fuzzy2') return {'out': _fuzzy2(node, def)};
        if (def.id == 'fuzzy2_gauss') return {'out': _fuzzy2Gauss(node, def)};
        if (def.id == 'observer_n') return {'out': _observerN(node, def)};
        if (def.id == 'lqg_n') return {'out': _lqgN(node, def)};
        if (def.id == 'kalman_n') return {'out': _kalmanN(node, def)};
        if (def.id == 'mahony') return _mahony(node, def);
        if (def.id == 'ekf_n') return {'out': _ekfN(node, def)};
        if (def.id == 'madgwick') return _madgwick(node, def);
        if (def.id == 'random_num') return {'out': _randomNum(node, def)};
        if (def.id == 'kalman1d') return {'out': _kalman(node, def)};
        if (def.id == 'debounce') return {'out': _debounce(node, def)};
        if (def.id == 'integrator') return {'out': _integrator(node, def)};
        if (def.id == 'rate_limit') return {'out': _rateLimit(node, def)};
        if (def.id == 'unit_delay') return {'out': _unitDelay(node, def)};
        if (def.id == 'press_type') return _pressType(node, def);
        if (def.id == 'derivative') return {'out': _derivative(node, def)};
        if (def.id == 'state_space2') return {'out': _stateSpace2(node, def)};
        if (def.id == 'tf_continuous') return {'out': _tfContinuous(node, def)};
        if (def.id == 'lqr2') return {'out': _lqr2(node, def)};
        if (def.id == 'goertzel') return {'out': _goertzel(node, def)};
        if (def.id == 'imu_mpu6050') return _imu(node, def);
        if (def.id == 'dht_sensor') return _dht(node, def);
        if (def.id == 'oled_text') return _text(node, def, 21);
        if (def.id == 'tft_text') return _text(node, def, 10);
        if (def.id == 'fft_peak') return _fftPeak(node, def);
        if (def.id == 'mpc_1') return {'out': _mpc1(node, def)};
        if (def.id == 'bitpack_tx') {
          _bitpackSend(node, def);
          return {};
        }
        if (def.id == 'bitpack_rx') return _bitpackRecv(node, def);
        if (def.id == 'counter') return _counter(node, def);
        if (def.id == 'sample_hold') return {'out': _sampleHold(node, def)};
        if (_newBlockIds.contains(def.id)) return _newBlock(node, def);
        throw SimulationError('unsupported control block ${def.id}');

      default:
        throw SimulationError('block ${def.id} has no simulator behaviour (sim type ${sim.type})');
    }
  }

  // ---- 1-pin bit link, counter, sample & hold ----------------------------

  /// Quantises [v] to [bits] bits over [lo]..[hi] and returns the value the
  /// receiver recovers. Mirrors the C++ encoder and decoder in the block JSON.
  static double bitpackRoundTrip(double v, int bits, double lo, double hi) {
    final span = hi - lo;
    var f = span > 0 ? (v - lo) / span : 0.0;
    f = f.clamp(0.0, 1.0).toDouble();
    final maxCode = math.pow(2, bits).toDouble() - 1;
    final code = (f * maxCode + 0.5).floorToDouble();
    return lo + code * (hi - lo) / maxCode;
  }

  /// One-pin link frames by channel: the value the receiver decodes. A sender
  /// publishes here; the multi-board simulator delivers it to the other boards.
  final Map<String, double> bitWire = {};

  String _channel(Node node, BlockDefinition def) =>
      (_param(node, def, 'channel') ?? 'BIT').toString();

  void _bitpackSend(Node node, BlockDefinition def) {
    final bits = _pNum(node, def, 'bits').toInt();
    final lo = _pNum(node, def, 'range_min');
    final hi = _pNum(node, def, 'range_max');
    final v = _num(_input(node, def, 'value', _pNum(node, def, 'value_default')), 0);
    bitWire[_channel(node, def)] = bitpackRoundTrip(v, bits, lo, hi);
  }

  Map<String, Object> _bitpackRecv(Node node, BlockDefinition def) {
    final ch = _channel(node, def);
    final ok = bitWire.containsKey(ch);
    return {'value': bitWire[ch] ?? 0.0, 'ok': ok};
  }

  Map<String, Object> _counter(Node node, BlockDefinition def) {
    // state: [previous count input (0/1), count]
    final st = _cntS.putIfAbsent(node.id, () => [0.0, _pNum(node, def, 'init')]);
    final init = _pNum(node, def, 'init');
    final max = _pNum(node, def, 'max');
    final c = _bool(_input(node, def, 'count', _param(node, def, 'count_default') as bool? ?? false));
    final r = _bool(_input(node, def, 'reset', _param(node, def, 'reset_default') as bool? ?? false));
    if (r) {
      st[1] = init;
    } else if (c && st[0] == 0) {
      if (st[1] < max) st[1] = st[1] + 1;
    }
    st[0] = c ? 1 : 0;
    return {'out': st[1], 'at_max': st[1] >= max};
  }

  double _sampleHold(Node node, BlockDefinition def) {
    // state: [previous trigger (0/1), held value]
    final st = _shS.putIfAbsent(node.id, () => [0.0, _pNum(node, def, 'init')]);
    final t = _bool(_input(node, def, 'trigger', _param(node, def, 'trigger_default') as bool? ?? false));
    if (t && st[0] == 0) {
      st[1] = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    }
    st[0] = t ? 1 : 0;
    return st[1];
  }

  // ---- v5 blocks: logic, math, algorithms, user interface -----------------

  static const _newBlockIds = {
    'logic_op', 'logic_not', 'mux4', 'clamp', 'math_fn',
    'toggle', 'sr_latch', 'high_pass', 'notch', 'freq_meter', 'quad_encoder',
    'rotary_encoder', 'keypad_4x4', 'joystick', 'lcd_16x2_i2c',
  };

  static const _keyChars = ['1', '2', '3', 'A', '4', '5', '6', 'B', '7', '8', '9', 'C', '*', '0', '#', 'D'];

  /// Level the board reads on [pin]. Unlisted pins use [unlisted]: true for
  /// pull-up inputs, false for plain inputs.
  bool _level(int pin, {required bool unlisted}) => inputs.digital[pin] ?? unlisted;

  double _dtSec(Node node, BlockDefinition def) => (_sampleMs(node, def) ?? 1) / 1000.0;

  Map<String, Object> _newBlock(Node node, BlockDefinition def) {
    bool bIn(String port, String pdef) => _bool(_input(node, def, port, _param(node, def, pdef) as bool? ?? false));
    double nIn(String port, String pdef) => _num(_input(node, def, port, _pNum(node, def, pdef)), 0);
    List<double> st(List<double> init) => _xS.putIfAbsent(node.id, () => init);
    final now = timeMs.toDouble();

    switch (def.id) {
      case 'logic_op':
        {
          final a = bIn('a', 'a_default');
          final b = bIn('b', 'b_default');
          final op = _param(node, def, 'op') as String;
          final r = switch (op) {
            'and' => a && b,
            'or' => a || b,
            'xor' => a != b,
            'nand' => !(a && b),
            'nor' => !(a || b),
            _ => throw SimulationError('unsupported logic op $op'),
          };
          return {'out': r};
        }
      case 'logic_not':
        return {'out': !bIn('in', 'in_default')};
      case 'mux4':
        {
          final idx = nIn('sel', 'sel_default').truncate().clamp(0, 3);
          return {'out': nIn('in$idx', 'in${idx}_default')};
        }
      case 'clamp':
        {
          var x = nIn('in', 'in_default');
          final lo = _pNum(node, def, 'lo');
          final hi = _pNum(node, def, 'hi');
          if (x < lo) x = lo;
          if (x > hi) x = hi;
          return {'out': x};
        }
      case 'math_fn':
        {
          final a = nIn('a', 'a_default');
          final b = nIn('b', 'b_default');
          final op = _param(node, def, 'op') as String;
          final r = switch (op) {
            'sqrt' => math.sqrt(math.max(a, 0.0)),
            'pow' => math.pow(a, b).toDouble(),
            'log' => math.log(math.max(a, 1e-9)),
            'exp' => math.exp(a),
            'sin' => math.sin(a),
            'cos' => math.cos(a),
            'floor' => a.floorToDouble(),
            'ceil' => a.ceilToDouble(),
            'round' => a.roundToDouble(),
            'mod' => a.remainder(b == 0 ? 1.0 : b),
            'sign' => a > 0 ? 1.0 : (a < 0 ? -1.0 : 0.0),
            _ => throw SimulationError('unsupported math function $op'),
          };
          return {'out': r};
        }
      case 'toggle':
        {
          // [previous input, state]
          final s = st([0.0, _param(node, def, 'init') == true ? 1.0 : 0.0]);
          final c = bIn('in', 'in_default');
          if (c && s[0] == 0) s[1] = 1 - s[1];
          s[0] = c ? 1 : 0;
          return {'out': s[1] == 1};
        }
      case 'sr_latch':
        {
          // [state]; reset wins over set
          final s = st([_param(node, def, 'init') == true ? 1.0 : 0.0]);
          final setIn = bIn('set', 'set_default');
          final resetIn = bIn('reset', 'reset_default');
          if (resetIn) {
            s[0] = 0;
          } else if (setIn) {
            s[0] = 1;
          }
          return {'out': s[0] == 1};
        }
      case 'high_pass':
        {
          // [initialised, x[n-1], y[n-1]]
          final s = st([0.0, 0.0, 0.0]);
          final x = nIn('in', 'in_default');
          final dt = _dtSec(node, def);
          final rc = 1.0 / (2.0 * math.pi * _pNum(node, def, 'cutoff_hz'));
          final a = rc / (rc + dt);
          if (s[0] == 0) {
            s[0] = 1;
            s[1] = x;
            s[2] = 0;
          }
          final y = a * (s[2] + x - s[1]);
          s[1] = x;
          s[2] = y;
          return {'out': y};
        }
      case 'notch':
        {
          // [initialised, x[n-1], x[n-2], y[n-1], y[n-2]]
          final s = st([0.0, 0.0, 0.0, 0.0, 0.0]);
          final x = nIn('in', 'in_default');
          final fs = 1000.0 / (_sampleMs(node, def) ?? 1);
          final w0 = 2.0 * math.pi * _pNum(node, def, 'f0') / fs;
          if (s[0] == 0) {
            s[0] = 1;
            s[1] = x;
            s[2] = x;
            s[3] = x;
            s[4] = x;
          }
          var y = x;
          if (w0 < math.pi) {
            final al = math.sin(w0) / (2.0 * _pNum(node, def, 'q'));
            final c = math.cos(w0);
            final a0 = 1.0 + al;
            final b0 = 1.0 / a0;
            final b1 = -2.0 * c / a0;
            final a2 = (1.0 - al) / a0;
            y = b0 * x + b1 * s[1] + b0 * s[2] - b1 * s[3] - a2 * s[4];
          }
          s[2] = s[1];
          s[1] = x;
          s[4] = s[3];
          s[3] = y;
          return {'out': y};
        }
      case 'freq_meter':
        {
          // [previous level, last rising edge (ms, -1 = none), frequency, valid]
          final s = st([0.0, -1.0, 0.0, 0.0]);
          final level = _level(_pNum(node, def, 'pin').toInt(), unlisted: false);
          final timeout = _pNum(node, def, 'timeout_ms');
          if (level && s[0] == 0) {
            if (s[1] >= 0) {
              s[2] = 1000.0 / (now - s[1]);
              s[3] = 1;
            }
            s[1] = now;
          }
          s[0] = level ? 1 : 0;
          if (s[1] < 0 || now - s[1] > timeout) {
            s[2] = 0;
            s[3] = 0;
          }
          return {'out': s[2], 'valid': s[3] == 1};
        }
      case 'quad_encoder':
        {
          // [previous A (-1 = unset), count, last speed time (ms), count then, speed]
          final s = st([-1.0, 0.0, 0.0, 0.0, 0.0]);
          final a = _level(_pNum(node, def, 'pin_a').toInt(), unlisted: true);
          final b = _level(_pNum(node, def, 'pin_b').toInt(), unlisted: true);
          final la = a ? 1.0 : 0.0;
          if (s[0] < 0) s[0] = la;
          if (la != s[0]) {
            s[1] += (a == b) ? 1.0 : -1.0;
            s[0] = la;
          }
          if (now - s[2] >= 100) {
            s[4] = (s[1] - s[3]) / ((now - s[2]) / 1000.0);
            s[3] = s[1];
            s[2] = now;
          }
          return {'out': s[1], 'speed': s[4]};
        }
      case 'rotary_encoder':
        {
          // [previous A, previous button, last edge (ms), value]
          final s = st([0.0, 0.0, 0.0, _pNum(node, def, 'start')]);
          final a = _level(_pNum(node, def, 'pin_a').toInt(), unlisted: true);
          final b = _level(_pNum(node, def, 'pin_b').toInt(), unlisted: true);
          final pressed = !_level(_pNum(node, def, 'pin_sw').toInt(), unlisted: true);
          if (a && s[0] == 0 && now - s[2] >= 3) {
            s[2] = now;
            s[3] += b ? -1.0 : 1.0;
            final hi = _pNum(node, def, 'max');
            final lo = _pNum(node, def, 'min');
            if (s[3] > hi) s[3] = hi;
            if (s[3] < lo) s[3] = lo;
          }
          final press = pressed && s[1] == 0;
          s[0] = a ? 1 : 0;
          s[1] = pressed ? 1 : 0;
          return {'value': s[3], 'press': press};
        }
      case 'keypad_4x4':
        {
          // [last key code]
          final s = st([0.0]);
          final rows = [for (final p in ['row0', 'row1', 'row2', 'row3']) _pNum(node, def, p).toInt()];
          final cols = [for (final p in ['col0', 'col1', 'col2', 'col3']) _pNum(node, def, p).toInt()];
          var found = -1;
          for (var r = 0; r < 4 && found < 0; r++) {
            for (var c = 0; c < 4; c++) {
              if (found < 0 && !_level(rows[r], unlisted: true) && !_level(cols[c], unlisted: true)) {
                found = r * 4 + c;
              }
            }
          }
          final key = found >= 0 ? _keyChars[found].codeUnitAt(0) : 0;
          final press = key != 0 && key != s[0];
          s[0] = key.toDouble();
          return {'key': key.toDouble(), 'press': press};
        }
      case 'joystick':
        {
          double axis(int pin) {
            final raw = (inputs.analog[pin] ?? 511.5).clamp(0.0, 1023.0).toDouble();
            var v = (raw - 511.5) / 511.5 * 100.0;
            if (v.abs() < _pNum(node, def, 'deadzone')) v = 0.0;
            return v;
          }

          final x = axis(_pNum(node, def, 'pin_x').toInt());
          var y = axis(_pNum(node, def, 'pin_y').toInt());
          if (_bool(_param(node, def, 'invert_y'))) y = -y;
          final button = !_level(_pNum(node, def, 'pin_sw').toInt(), unlisted: true);
          return {'x': x, 'y': y, 'button': button};
        }
      case 'lcd_16x2_i2c':
        {
          final col = _pNum(node, def, 'col').toInt().clamp(0, 15);
          final row = _pNum(node, def, 'row').toInt().clamp(0, 1);
          final dec = _pNum(node, def, 'decimals').toInt().clamp(0, 3);
          final v = _num(_input(node, def, 'value', _pNum(node, def, 'value_default')), 0);
          final label = _param(node, def, 'label') as String? ?? '';
          var s = '$label${v.toStringAsFixed(dec)}';
          if (s.length > 16 - col) s = s.substring(0, 16 - col);
          final rows = _lcdRows.putIfAbsent(node.id, () => [' ' * 16, ' ' * 16]);
          rows[row] = (' ' * col + s).padRight(16).substring(0, 16);
          return {};
        }
      default:
        throw SimulationError('unsupported v5 block ${def.id}');
    }
  }

  /// Sample period in ms for a block (null = every step), as in the IR.
  int? _sampleMs(Node node, BlockDefinition def) {
    final prm = def.param('sample_time');
    final seconds = prm != null
        ? ((node.params['sample_time'] ?? prm.defaultValue) as num).toDouble()
        : def.sampleTime;
    final ms = (seconds * 1000).round();
    return ms > 0 ? ms : null;
  }

  /// True when a sampled block runs in this step (same guard as the generated code).
  bool _sampleDue(Node node, BlockDefinition def) {
    final ms = _sampleMs(node, def);
    if (ms == null) return true;
    final last = _lastRun[node.id];
    if (last == null || timeMs - last >= ms) {
      _lastRun[node.id] = timeMs;
      return true;
    }
    return false;
  }

  double _rms(Node node, BlockDefinition def) {
    final n = (_param(node, def, 'window') as num).toInt();
    final buf = _rmsBuf.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    var idx = _rmsIdx[node.id] ?? 0;
    var sum = _rmsSum[node.id] ?? 0.0;
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    sum -= buf[idx] * buf[idx];
    buf[idx] = x;
    sum += x * x;
    if (sum < 0.0) sum = 0.0;
    idx = (idx + 1) % n;
    _rmsIdx[node.id] = idx;
    _rmsSum[node.id] = sum;
    return math.sqrt(sum / n);
  }

  double _peakHold(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final ms = _sampleMs(node, def) ?? 1;
    final q = (_pkHeld[node.id] ?? 0.0) - _pNum(node, def, 'decay') * ms / 1000.0;
    final v = x > q ? x : q;
    _pkHeld[node.id] = v;
    return v;
  }

  double _deadband(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final c = _pNum(node, def, 'center');
    final b = _pNum(node, def, 'band');
    return (x - c).abs() <= b ? c : x;
  }

  double _median(Node node, BlockDefinition def) {
    final n = (_param(node, def, 'window') as num).toInt();
    final buf = _medBuf.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    final idx = _medIdx[node.id] ?? 0;
    buf[idx] = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    _medIdx[node.id] = (idx + 1) % n;
    final t = List<double>.from(buf)..sort();
    if (n % 2 == 1) return t[n ~/ 2];
    return 0.5 * (t[n ~/ 2 - 1] + t[n ~/ 2]);
  }

  bool _zeroCross(Node node, BlockDefinition def) {
    final cur = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0) > _pNum(node, def, 'threshold');
    final hadPrev = _zcPrev.containsKey(node.id);
    final prev = _zcPrev[node.id] ?? false;
    _zcPrev[node.id] = cur;
    if (!hadPrev || cur == prev) return false;
    final mode = _param(node, def, 'mode') as String? ?? 'rising';
    if (mode == 'both') return true;
    return (mode == 'rising') == cur;
  }

  double _pi(Node node, BlockDefinition def) {
    final dt = (_sampleMs(node, def) ?? 1) / 1000.0;
    final pv = _num(_input(node, def, 'pv', _pNum(node, def, 'pv_default')), 0);
    final sp = _num(_input(node, def, 'sp', _pNum(node, def, 'sp_default')), 0);
    final kp = _pNum(node, def, 'kp'), ki = _pNum(node, def, 'ki');
    final lo = _pNum(node, def, 'out_min'), hi = _pNum(node, def, 'out_max');
    final e = sp - pv;
    final integ = _pidI[node.id] ?? 0.0;
    final u = kp * e + integ;
    if (u > hi) return hi;
    if (u < lo) return lo;
    _pidI[node.id] = integ + ki * e * dt;
    return u;
  }

  double _lowPass(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final a = _pNum(node, def, 'alpha');
    final y = _lpY.containsKey(node.id) ? _lpY[node.id]! : x;
    final ny = y + a * (x - y);
    _lpY[node.id] = ny;
    return ny;
  }

  double _wave(Node node, BlockDefinition def) {
    final f = _pNum(node, def, 'frequency');
    final amp = _pNum(node, def, 'amplitude');
    final off = _pNum(node, def, 'offset');
    final shape = _param(node, def, 'shape') as String? ?? 'sine';
    final ph = ((timeMs / 1000.0) * f) % 1.0;
    final double v;
    switch (shape) {
      case 'sine':
        v = math.sin(ph * 2.0 * math.pi);
      case 'square':
        v = ph < 0.5 ? 1.0 : -1.0;
      case 'sawtooth':
        v = 2.0 * ph - 1.0;
      case 'step':
        v = (ph * 4.0).floorToDouble() / 4.0 * 2.0 - 1.0;
      case 'ramp':
        v = ph;
      case 'noise':
        // deterministic LCG so simulator runs are repeatable
        final st = ((_noiseState[node.id] ?? 12345) * 1103515245 + 12345) & 0x7fffffff;
        _noiseState[node.id] = st;
        v = st / 0x7fffffff * 2.0 - 1.0;
      default:
        v = ph < 0.5 ? 4.0 * ph - 1.0 : 3.0 - 4.0 * ph;
    }
    return off + amp * v;
  }

  double _iir(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final st = _iirS.putIfAbsent(node.id, () => List<double>.filled(4, 0.0)); // x1, x2, y1, y2
    final y = _pNum(node, def, 'b0') * x + _pNum(node, def, 'b1') * st[0] + _pNum(node, def, 'b2') * st[1] -
        _pNum(node, def, 'a1') * st[2] - _pNum(node, def, 'a2') * st[3];
    st[1] = st[0];
    st[0] = x;
    st[3] = st[2];
    st[2] = y;
    return y;
  }

  double _windowStats(Node node, BlockDefinition def) {
    final n = (_param(node, def, 'window') as num).toInt();
    final buf = _wsBuf.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    final idx = _wsIdx[node.id] ?? 0;
    buf[idx] = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    _wsIdx[node.id] = (idx + 1) % n;
    var m = 0.0;
    for (final x in buf) {
      m += x;
    }
    m /= n;
    var v = 0.0;
    for (final x in buf) {
      final d = x - m;
      v += d * d;
    }
    v /= n;
    final mode = _param(node, def, 'mode') as String? ?? 'mean';
    if (mode == 'mean') return m;
    if (mode == 'variance') return v;
    return math.sqrt(v);
  }

  double _filterPreset(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final ms = _sampleMs(node, def) ?? 1;
    final fs = 1000.0 / ms;
    final coef = _fpCoef.putIfAbsent(node.id, () {
      final f = math.min(_pNum(node, def, 'cutoff'), 0.49 * fs);
      final q = _pNum(node, def, 'q');
      final w = 2.0 * math.pi * f / fs;
      final c = math.cos(w);
      final al = math.sin(w) / (2.0 * q);
      final type = _param(node, def, 'ftype') as String? ?? 'lowpass';
      double b0, b1, b2;
      switch (type) {
        case 'lowpass':
          b0 = (1.0 - c) / 2.0; b1 = 1.0 - c; b2 = (1.0 - c) / 2.0;
        case 'highpass':
          b0 = (1.0 + c) / 2.0; b1 = -(1.0 + c); b2 = (1.0 + c) / 2.0;
        case 'bandpass':
          b0 = al; b1 = 0.0; b2 = -al;
        default:
          b0 = 1.0; b1 = -2.0 * c; b2 = 1.0;
      }
      final a0 = 1.0 + al;
      return [b0 / a0, b1 / a0, b2 / a0, (-2.0 * c) / a0, (1.0 - al) / a0];
    });
    final st = _fpState.putIfAbsent(node.id, () => List<double>.filled(4, 0.0)); // x1, x2, y1, y2
    final y = coef[0] * x + coef[1] * st[0] + coef[2] * st[1] - coef[3] * st[2] - coef[4] * st[3];
    st[1] = st[0];
    st[0] = x;
    st[3] = st[2];
    st[2] = y;
    return y;
  }

  double _linreg(Node node, BlockDefinition def) {
    final n = (_param(node, def, 'window') as num).toInt();
    final buf = _lrBuf.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    final idx = _lrIdx[node.id] ?? 0;
    buf[idx] = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    _lrIdx[node.id] = (idx + 1) % n;
    var sx = 0.0, sy = 0.0, sxy = 0.0, sxx = 0.0;
    for (var i = 0; i < n; i++) {
      final y = buf[(idx + 1 + i) % n]; // oldest first, matching the C++ loop
      final x = i.toDouble();
      sx += x;
      sy += y;
      sxy += x * y;
      sxx += x * x;
    }
    final m = (n * sxy - sx * sy) / (n * sxx - sx * sx);
    final b = (sy - m * sx) / n;
    final mode = _param(node, def, 'mode') as String? ?? 'slope';
    if (mode == 'slope') return m;
    if (mode == 'intercept') return b;
    return b + m * n;
  }

  final Map<String, List<double>> _obS = {}; // observer state estimate

  /// Luenberger observer: ŷ = C·x̂ + D·u; x̂ ← A·x̂ + B·u + L·(y − ŷ). Output is ŷ from x̂ before this sample's correction (same timing as state_space_n).
  double _observerN(Node node, BlockDefinition def) {
    final u = _num(_input(node, def, 'u', _pNum(node, def, 'u_default')), 0);
    final y = _num(_input(node, def, 'y', _pNum(node, def, 'y_default')), 0);
    final a = parseList(_param(node, def, 'a')) ?? const <double>[];
    final b = parseList(_param(node, def, 'b')) ?? const <double>[];
    final c = parseList(_param(node, def, 'c')) ?? const <double>[];
    final l = parseList(_param(node, def, 'l')) ?? const <double>[];
    final n = b.length;
    if (n == 0 || a.length != n * n || c.length != n || l.length != n) return 0.0;
    final x = _obS.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    final d = _pNum(node, def, 'd');
    var yh = d * u;
    for (var i = 0; i < n; i++) {
      yh += c[i] * x[i];
    }
    final e = y - yh;
    final nx = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      var s = b[i] * u + l[i] * e;
      for (var j = 0; j < n; j++) {
        s += a[i * n + j] * x[j];
      }
      nx[i] = s;
    }
    for (var i = 0; i < n; i++) {
      x[i] = nx[i];
    }
    return yh;
  }

  final Map<String, List<double>> _lqS = {}; // LQG state estimate

  /// Estimator + state feedback: e = y − C·x̂; x̂c = x̂ + L·e; u = clamp(r − K·x̂c); x̂ ← A·x̂c + B·u.
  double _lqgN(Node node, BlockDefinition def) {
    final y = _num(_input(node, def, 'y', _pNum(node, def, 'y_default')), 0);
    final r = _num(_input(node, def, 'r', _pNum(node, def, 'r_default')), 0);
    final a = parseList(_param(node, def, 'a')) ?? const <double>[];
    final b = parseList(_param(node, def, 'b')) ?? const <double>[];
    final c = parseList(_param(node, def, 'c')) ?? const <double>[];
    final l = parseList(_param(node, def, 'l')) ?? const <double>[];
    final k = parseList(_param(node, def, 'k')) ?? const <double>[];
    final n = b.length;
    if (n == 0 || a.length != n * n || c.length != n || l.length != n || k.length != n) return 0.0;
    final x = _lqS.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    var yh = 0.0;
    for (var i = 0; i < n; i++) {
      yh += c[i] * x[i];
    }
    final e = y - yh;
    final xc = List<double>.generate(n, (i) => x[i] + l[i] * e);
    var u = r;
    for (var i = 0; i < n; i++) {
      u -= k[i] * xc[i];
    }
    final lo = _pNum(node, def, 'umin'), hi = _pNum(node, def, 'umax');
    if (u < lo) u = lo;
    if (u > hi) u = hi;
    for (var i = 0; i < n; i++) {
      var s = b[i] * u;
      for (var j = 0; j < n; j++) {
        s += a[i * n + j] * xc[j];
      }
      x[i] = s;
    }
    return u;
  }

  final Map<String, List<String>> _lcdRows = {}; // text shown on each LCD row (16 characters)

  /// Text currently shown on row [row] (0 or 1) of an lcd_num block, or null if it has not been drawn yet.
  String? lcdRow(String nodeId, int row) => _lcdRows[nodeId]?[row];

  final Map<String, List<double>> _bzS = {}; // melody state [index, start ms, previous play]
  final Map<String, List<double>> _mhS = {}; // [q0, q1, q2, q3, ibx, iby, ibz]

  /// Mahony complementary filter (IMU only). Accel in any unit (normalised), gyro in deg/s.
  /// Output roll and pitch in degrees. Same arithmetic as the generated code.
  Map<String, Object> _mahony(Node node, BlockDefinition def) {
    double inp(String name) => _num(_input(node, def, name, _pNum(node, def, '${name}_default')), 0);
    var ax = inp('ax'), ay = inp('ay'), az = inp('az');
    const d2r = 0.017453292519943295;
    var gx = inp('gx') * d2r, gy = inp('gy') * d2r, gz = inp('gz') * d2r;
    final dt = (_sampleMs(node, def) ?? 10) / 1000.0;
    final kp = _pNum(node, def, 'kp'), ki = _pNum(node, def, 'ki');
    final st = _mhS.putIfAbsent(node.id, () => [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
    final q0 = st[0], q1 = st[1], q2 = st[2], q3 = st[3];
    final norm = math.sqrt(ax * ax + ay * ay + az * az);
    if (norm > 1e-9) {
      ax /= norm;
      ay /= norm;
      az /= norm;
      final vx = 2.0 * (q1 * q3 - q0 * q2);
      final vy = 2.0 * (q0 * q1 + q2 * q3);
      final vz = q0 * q0 - q1 * q1 - q2 * q2 + q3 * q3;
      final ex = ay * vz - az * vy, ey = az * vx - ax * vz, ez = ax * vy - ay * vx;
      st[4] += ki * ex * dt;
      st[5] += ki * ey * dt;
      st[6] += ki * ez * dt;
      gx += kp * ex + st[4];
      gy += kp * ey + st[5];
      gz += kp * ez + st[6];
    }
    final d0 = 0.5 * (-q1 * gx - q2 * gy - q3 * gz);
    final d1 = 0.5 * (q0 * gx + q2 * gz - q3 * gy);
    final d2 = 0.5 * (q0 * gy - q1 * gz + q3 * gx);
    final d3 = 0.5 * (q0 * gz + q1 * gy - q2 * gx);
    var n0 = q0 + d0 * dt, n1 = q1 + d1 * dt, n2 = q2 + d2 * dt, n3 = q3 + d3 * dt;
    final nq = math.sqrt(n0 * n0 + n1 * n1 + n2 * n2 + n3 * n3);
    n0 /= nq;
    n1 /= nq;
    n2 /= nq;
    n3 /= nq;
    st[0] = n0;
    st[1] = n1;
    st[2] = n2;
    st[3] = n3;
    const r2d = 57.29577951308232;
    final roll = math.atan2(2.0 * (n0 * n1 + n2 * n3), 1.0 - 2.0 * (n1 * n1 + n2 * n2)) * r2d;
    final sp = (2.0 * (n0 * n2 - n3 * n1)).clamp(-1.0, 1.0);
    final pitch = math.asin(sp) * r2d;
    return {'roll': roll, 'pitch': pitch};
  }

  final Map<String, List<double>> _mdS = {}; // [q0, q1, q2, q3]

  /// Madgwick filter (IMU only): one gradient-descent step on the accelerometer error per sample,
  /// then the quaternion rate is q̇ = ½·q⊗ω − β·∇f/|∇f|. Same units and outputs as the Mahony block.
  Map<String, Object> _madgwick(Node node, BlockDefinition def) {
    double inp(String name) => _num(_input(node, def, name, _pNum(node, def, '${name}_default')), 0);
    var ax = inp('ax'), ay = inp('ay'), az = inp('az');
    const d2r = 0.017453292519943295;
    final gx = inp('gx') * d2r, gy = inp('gy') * d2r, gz = inp('gz') * d2r;
    final dt = (_sampleMs(node, def) ?? 10) / 1000.0;
    final beta = _pNum(node, def, 'beta');
    final st = _mdS.putIfAbsent(node.id, () => [1.0, 0.0, 0.0, 0.0]);
    final q0 = st[0], q1 = st[1], q2 = st[2], q3 = st[3];
    var d0 = 0.5 * (-q1 * gx - q2 * gy - q3 * gz);
    var d1 = 0.5 * (q0 * gx + q2 * gz - q3 * gy);
    var d2 = 0.5 * (q0 * gy - q1 * gz + q3 * gx);
    var d3 = 0.5 * (q0 * gz + q1 * gy - q2 * gx);
    final norm = math.sqrt(ax * ax + ay * ay + az * az);
    if (norm > 1e-9) {
      ax /= norm;
      ay /= norm;
      az /= norm;
      final f1 = 2.0 * (q1 * q3 - q0 * q2) - ax;
      final f2 = 2.0 * (q0 * q1 + q2 * q3) - ay;
      final f3 = 2.0 * (0.5 - q1 * q1 - q2 * q2) - az;
      var s0 = -2.0 * q2 * f1 + 2.0 * q1 * f2;
      var s1 = 2.0 * q3 * f1 + 2.0 * q0 * f2 - 4.0 * q1 * f3;
      var s2 = -2.0 * q0 * f1 + 2.0 * q3 * f2 - 4.0 * q2 * f3;
      var s3 = 2.0 * q1 * f1 + 2.0 * q2 * f2;
      final sn = math.sqrt(s0 * s0 + s1 * s1 + s2 * s2 + s3 * s3);
      if (sn > 1e-12) {
        s0 /= sn;
        s1 /= sn;
        s2 /= sn;
        s3 /= sn;
        d0 -= beta * s0;
        d1 -= beta * s1;
        d2 -= beta * s2;
        d3 -= beta * s3;
      }
    }
    var n0 = q0 + d0 * dt, n1 = q1 + d1 * dt, n2 = q2 + d2 * dt, n3 = q3 + d3 * dt;
    final nq = math.sqrt(n0 * n0 + n1 * n1 + n2 * n2 + n3 * n3);
    n0 /= nq;
    n1 /= nq;
    n2 /= nq;
    n3 /= nq;
    st[0] = n0;
    st[1] = n1;
    st[2] = n2;
    st[3] = n3;
    const r2d = 57.29577951308232;
    final roll = math.atan2(2.0 * (n0 * n1 + n2 * n3), 1.0 - 2.0 * (n1 * n1 + n2 * n2)) * r2d;
    final pitch = math.asin((2.0 * (n0 * n2 - n3 * n1)).clamp(-1.0, 1.0)) * r2d;
    return {'roll': roll, 'pitch': pitch};
  }

  final Map<String, List<double>> _ekX = {}; // EKF state estimate
  final Map<String, List<double>> _ekP = {}; // EKF covariance, row-major

  /// Extended Kalman filter with a nonlinear model given as safe expressions.
  /// F = ∂f/∂x at x (central differences, step 0.001); H = ∂h/∂x at x⁻.
  /// Predict: x⁻ = f(x, u), P⁻ = F·P·Fᵀ + Q. Update: S = H·P⁻·Hᵀ + R, K = P⁻·Hᵀ ÷ S, x = x⁻ + K·(y − h(x⁻)).
  double _ekfN(Node node, BlockDefinition def) {
    const dl = 0.001;
    final u = _num(_input(node, def, 'u', _pNum(node, def, 'u_default')), 0);
    final y = _num(_input(node, def, 'y', _pNum(node, def, 'y_default')), 0);
    final fs = splitExprs(_param(node, def, 'f') as String? ?? '');
    final nx = fs.length;
    if (nx < 1 || nx > 4) return 0.0;
    final pv = parseList(_param(node, def, 'p')) ?? const <double>[];
    final q = parseList(_param(node, def, 'q')) ?? const <double>[];
    final xinit = parseList(_param(node, def, 'xinit')) ?? const <double>[];
    final pinit = parseList(_param(node, def, 'pinit')) ?? const <double>[];
    if (q.length != nx || xinit.length != nx || pinit.length != nx * nx) return 0.0;
    final r = _pNum(node, def, 'r');
    final List<Ex> f;
    final Ex h;
    try {
      f = [for (final s in fs) parseExpr(s, nx: nx, np: pv.length)];
      h = parseExpr(_param(node, def, 'h') as String? ?? '', nx: nx, np: pv.length);
    } on ExprError {
      return 0.0;
    }
    final x = _ekX.putIfAbsent(node.id, () => List<double>.from(xinit));
    final p = _ekP.putIfAbsent(node.id, () => List<double>.from(pinit));

    // F at x
    final jf = List<double>.filled(nx * nx, 0.0);
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nx; j++) {
        final xa = List<double>.from(x), xb = List<double>.from(x);
        xa[j] += dl;
        xb[j] -= dl;
        jf[i * nx + j] = (evalExpr(f[i], xa, u, pv) - evalExpr(f[i], xb, u, pv)) / (2 * dl);
      }
    }
    final xp = List<double>.generate(nx, (i) => evalExpr(f[i], x, u, pv));
    final t = List<double>.filled(nx * nx, 0.0);
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nx; j++) {
        var s = 0.0;
        for (var k = 0; k < nx; k++) {
          s += jf[i * nx + k] * p[k * nx + j];
        }
        t[i * nx + j] = s;
      }
    }
    final pp = List<double>.filled(nx * nx, 0.0);
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nx; j++) {
        var s = 0.0;
        for (var k = 0; k < nx; k++) {
          s += t[i * nx + k] * jf[j * nx + k];
        }
        pp[i * nx + j] = s + (i == j ? q[i] : 0.0);
      }
    }
    // H at xp
    final hm = List<double>.filled(nx, 0.0);
    for (var j = 0; j < nx; j++) {
      final xa = List<double>.from(xp), xb = List<double>.from(xp);
      xa[j] += dl;
      xb[j] -= dl;
      hm[j] = (evalExpr(h, xa, u, pv) - evalExpr(h, xb, u, pv)) / (2 * dl);
    }
    final yh = evalExpr(h, xp, u, pv);
    final ph = List<double>.generate(nx, (i) {
      var s = 0.0;
      for (var j = 0; j < nx; j++) {
        s += pp[i * nx + j] * hm[j];
      }
      return s;
    });
    var sNum = r;
    for (var i = 0; i < nx; i++) {
      sNum += hm[i] * ph[i];
    }
    final kg = List<double>.generate(nx, (i) => ph[i] / sNum);
    final e = y - yh;
    for (var i = 0; i < nx; i++) {
      x[i] = xp[i] + kg[i] * e;
    }
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nx; j++) {
        p[i * nx + j] = pp[i * nx + j] - kg[i] * ph[j];
      }
    }
    return evalExpr(h, x, u, pv);
  }

  final Map<String, List<double>> _kfX = {}; // state estimate
  final Map<String, List<double>> _kfP = {}; // covariance, row-major N×N

  /// Discrete Kalman filter with one measurement: predict (x⁻ = A·x + B·u, P⁻ = A·P·Aᵀ + Q),
  /// then update (S = C·P⁻·Cᵀ + R, K = P⁻·Cᵀ ÷ S, x = x⁻ + K·(y − C·x⁻), P = P⁻ − K·C·P⁻).
  /// Output is the filtered measurement C·x after the update.
  double _kalmanN(Node node, BlockDefinition def) {
    final u = _num(_input(node, def, 'u', _pNum(node, def, 'u_default')), 0);
    final y = _num(_input(node, def, 'y', _pNum(node, def, 'y_default')), 0);
    final a = parseList(_param(node, def, 'a')) ?? const <double>[];
    final b = parseList(_param(node, def, 'b')) ?? const <double>[];
    final c = parseList(_param(node, def, 'c')) ?? const <double>[];
    final q = parseList(_param(node, def, 'q')) ?? const <double>[];
    final p0 = parseList(_param(node, def, 'p0')) ?? const <double>[];
    final r = _pNum(node, def, 'r');
    final n = b.length;
    if (n == 0 || a.length != n * n || c.length != n || q.length != n || p0.length != n * n) return 0.0;
    final x = _kfX.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    final p = _kfP.putIfAbsent(node.id, () => List<double>.from(p0));
    // predict
    final xp = List<double>.generate(n, (i) {
      var s = b[i] * u;
      for (var j = 0; j < n; j++) {
        s += a[i * n + j] * x[j];
      }
      return s;
    });
    final t = List<double>.filled(n * n, 0.0); // A·P
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        var s = 0.0;
        for (var k = 0; k < n; k++) {
          s += a[i * n + k] * p[k * n + j];
        }
        t[i * n + j] = s;
      }
    }
    final pp = List<double>.filled(n * n, 0.0); // A·P·Aᵀ + Q
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        var s = 0.0;
        for (var k = 0; k < n; k++) {
          s += t[i * n + k] * a[j * n + k];
        }
        pp[i * n + j] = s + (i == j ? q[i] : 0.0);
      }
    }
    // update
    var yp = 0.0;
    for (var i = 0; i < n; i++) {
      yp += c[i] * xp[i];
    }
    final pc = List<double>.generate(n, (i) {
      var s = 0.0;
      for (var j = 0; j < n; j++) {
        s += pp[i * n + j] * c[j];
      }
      return s;
    });
    var sNum = r;
    for (var i = 0; i < n; i++) {
      sNum += c[i] * pc[i];
    }
    final kg = List<double>.generate(n, (i) => pc[i] / sNum);
    final e = y - yp;
    for (var i = 0; i < n; i++) {
      x[i] = xp[i] + kg[i] * e;
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        p[i * n + j] = pp[i * n + j] - kg[i] * pc[j];
      }
    }
    var out = 0.0;
    for (var i = 0; i < n; i++) {
      out += c[i] * x[i];
    }
    return out;
  }

  /// Segment index and fraction of x on sorted centres c (same rule as the generated code).
  (int, double) _fzSeg(double x, List<double> c) {
    if (x <= c[0]) return (0, 0.0);
    if (x >= c[c.length - 1]) return (c.length - 2, 1.0);
    for (var i = 0; i < c.length - 1; i++) {
      if (x < c[i + 1]) return (i, (x - c[i]) / (c[i + 1] - c[i]));
    }
    return (c.length - 2, 1.0);
  }

  /// Two-input Takagi-Sugeno controller: triangular sets (partition of unity), product AND, weighted-average output.
  double _fuzzy2(Node node, BlockDefinition def) {
    final e = _num(_input(node, def, 'e', _pNum(node, def, 'e_default')), 0);
    final de = _num(_input(node, def, 'de', _pNum(node, def, 'de_default')), 0);
    final ce = parseList(_param(node, def, 'ce')) ?? const <double>[];
    final cd = parseList(_param(node, def, 'cd')) ?? const <double>[];
    final rules = parseList(_param(node, def, 'rules')) ?? const <double>[];
    final ne = ce.length, nd = cd.length;
    if (ne < 2 || nd < 2 || rules.length != ne * nd) return 0.0;
    final (i0, f0) = _fzSeg(e, ce);
    final (j0, f1) = _fzSeg(de, cd);
    var num = 0.0, den = 0.0;
    for (var a = 0; a < 2; a++) {
      for (var b = 0; b < 2; b++) {
        final w = (a == 1 ? f0 : 1.0 - f0) * (b == 1 ? f1 : 1.0 - f1);
        num += w * rules[(i0 + a) * nd + (j0 + b)];
        den += w;
      }
    }
    return den > 1e-9 ? num / den : 0.0;
  }

  /// Normalised Gaussian memberships of x over the sets with centres c and width s (null if all are ~0).
  List<double>? _gaussMem(double x, List<double> c, double s) {
    final raw = [for (final ci in c) math.exp(-0.5 * math.pow((x - ci) / s, 2))];
    final sum = raw.fold(0.0, (a, b) => a + b);
    if (sum < 1e-12) return null;
    return [for (final r in raw) r / sum];
  }

  /// Two-input Takagi-Sugeno controller with Gaussian sets: memberships normalised per input, product AND, weighted sum.
  double _fuzzy2Gauss(Node node, BlockDefinition def) {
    final e = _num(_input(node, def, 'e', _pNum(node, def, 'e_default')), 0);
    final de = _num(_input(node, def, 'de', _pNum(node, def, 'de_default')), 0);
    final ce = parseList(_param(node, def, 'ce')) ?? const <double>[];
    final cd = parseList(_param(node, def, 'cd')) ?? const <double>[];
    final rules = parseList(_param(node, def, 'rules')) ?? const <double>[];
    final se = _pNum(node, def, 'sigma_e'), sd = _pNum(node, def, 'sigma_d');
    final ne = ce.length, nd = cd.length;
    if (ne < 2 || nd < 2 || rules.length != ne * nd || se <= 0 || sd <= 0) return 0.0;
    final me = _gaussMem(e, ce, se), md = _gaussMem(de, cd, sd);
    if (me == null || md == null) return 0.0;
    var out = 0.0;
    for (var i = 0; i < ne; i++) {
      for (var j = 0; j < nd; j++) {
        out += me[i] * md[j] * rules[i * nd + j];
      }
    }
    return out;
  }

  /// Discrete state space with N states: x' = A·x + B·u, y = C·x + D·u (A is row-major, N×N).
  double _ssN(Node node, BlockDefinition def) {
    final u = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final a = parseList(_param(node, def, 'a')) ?? const <double>[];
    final b = parseList(_param(node, def, 'b')) ?? const <double>[];
    final c = parseList(_param(node, def, 'c')) ?? const <double>[];
    final n = b.length;
    if (n == 0 || a.length != n * n || c.length != n) return 0.0;
    final x = _ssNS.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    var y = _pNum(node, def, 'd') * u;
    for (var i = 0; i < n; i++) {
      y += c[i] * x[i];
    }
    final nx = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      var s = b[i] * u;
      for (var j = 0; j < n; j++) {
        s += a[i * n + j] * x[j];
      }
      nx[i] = s;
    }
    for (var i = 0; i < n; i++) {
      x[i] = nx[i];
    }
    return y;
  }

  /// Piecewise-linear table lookup; outside the table the output is clamped to the end values.
  double _lookup(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final xs = parseList(_param(node, def, 'xs')) ?? const <double>[0, 1];
    final ys = parseList(_param(node, def, 'ys')) ?? const <double>[0, 1];
    final n = xs.length < ys.length ? xs.length : ys.length;
    if (x <= xs[0]) return ys[0];
    for (var i = 0; i < n - 1; i++) {
      if (x <= xs[i + 1]) {
        final t = (x - xs[i]) / (xs[i + 1] - xs[i]);
        return ys[i] + t * (ys[i + 1] - ys[i]);
      }
    }
    return ys[n - 1];
  }

  double _interp(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final x0 = _pNum(node, def, 'x0'), y0 = _pNum(node, def, 'y0');
    final x1 = _pNum(node, def, 'x1'), y1 = _pNum(node, def, 'y1');
    final d = x1 - x0;
    if (d.abs() < 1e-9) return y0;
    var t = (x - x0) / d;
    if ((_param(node, def, 'range') as String? ?? 'clamp') == 'clamp') {
      if (t < 0.0) t = 0.0;
      if (t > 1.0) t = 1.0;
    }
    return y0 + t * (y1 - y0);
  }

  double _randomNum(Node node, BlockDefinition def) {
    final st = ((_noiseState[node.id] ?? 777) * 1103515245 + 12345) & 0x7fffffff;
    _noiseState[node.id] = st;
    final r = (st % 1001) / 1000.0;
    final lo = _pNum(node, def, 'lo'), hi = _pNum(node, def, 'hi');
    return lo + (hi - lo) * r;
  }

  double _kalman(Node node, BlockDefinition def) {
    final z = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final q = _pNum(node, def, 'q'), r = _pNum(node, def, 'r');
    final first = !_kfS.containsKey(node.id);
    final st = _kfS.putIfAbsent(node.id, () => [z, 1.0]); // [x, p]
    if (first) return st[0]; // first sample is the estimate; no update yet
    st[1] += q;
    final k = st[1] / (st[1] + r);
    st[0] += k * (z - st[0]);
    st[1] = (1.0 - k) * st[1];
    return st[0];
  }

  bool _debounce(Node node, BlockDefinition def) {
    final c = _bool(_input(node, def, 'in', _param(node, def, 'in_default') as bool? ?? false));
    final ms = (_param(node, def, 'time_ms') as num).toInt();
    final st = _dbS.putIfAbsent(node.id, () => [0.0, 0.0, timeMs.toDouble()]);
    if ((c ? 1.0 : 0.0) != st[1]) {
      st[1] = c ? 1.0 : 0.0;
      st[2] = timeMs.toDouble();
    }
    if (st[1] != st[0] && timeMs - st[2] >= ms) st[0] = st[1];
    return st[0] == 1.0;
  }

  double _integrator(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final reset = _bool(_input(node, def, 'reset', _param(node, def, 'reset_default') as bool? ?? false));
    final init = _pNum(node, def, 'init');
    final dt = (_sampleMs(node, def) ?? 1) / 1000.0;
    final st = _intS.putIfAbsent(node.id, () => [init, 0.0, 0.0]);
    if (reset) {
      st[0] = init;
    } else if (st[2] == 1.0) {
      st[0] += 0.5 * (st[1] + x) * dt;
      final hi = _pNum(node, def, 'out_max'), lo = _pNum(node, def, 'out_min');
      if (st[0] > hi) st[0] = hi;
      if (st[0] < lo) st[0] = lo;
    }
    st[1] = x;
    st[2] = 1.0;
    return st[0];
  }

  double _rateLimit(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final st = _rlS.putIfAbsent(node.id, () => [x, 0.0]);
    if (st[1] == 0.0) {
      st[1] = 1.0;
      st[0] = x;
      return x;
    }
    final m = _pNum(node, def, 'max_rate') * (_sampleMs(node, def) ?? 1) / 1000.0;
    var d = x - st[0];
    if (d > m) d = m;
    if (d < -m) d = -m;
    st[0] += d;
    return st[0];
  }

  double _unitDelay(Node node, BlockDefinition def) {
    final out = _udS[node.id] ?? 0.0;
    _udS[node.id] = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    return out;
  }

  Map<String, Object> _pressType(Node node, BlockDefinition def) {
    final c = _bool(_input(node, def, 'in', _param(node, def, 'in_default') as bool? ?? false));
    final longMs = (_param(node, def, 'long_ms') as num).toInt();
    final gapMs = (_param(node, def, 'gap_ms') as num).toInt();
    final st = _ptS.putIfAbsent(node.id, () => [0.0, 0.0, 0.0, 0.0]); // prev, press start, last release, pending
    final now = timeMs.toDouble();
    var click = false, longP = false, dbl = false;
    if (c && st[0] == 0.0) st[1] = now;
    if (!c && st[0] == 1.0) {
      if (now - st[1] >= longMs) {
        longP = true;
        st[3] = 0.0;
      } else if (st[3] == 1.0 && now - st[2] <= gapMs) {
        dbl = true;
        st[3] = 0.0;
      } else {
        st[3] = 1.0;
        st[2] = now;
      }
    }
    if (st[3] == 1.0 && now - st[2] > gapMs) {
      click = true;
      st[3] = 0.0;
    }
    st[0] = c ? 1.0 : 0.0;
    return {'click': click, 'long_press': longP, 'double_click': dbl};
  }

  /// Solenoid driver on a PWM pin: full duty for pull-in, then the hold duty I_hold·R/V; cut off after max_on_ms
  /// until the input goes low again (thermal protection). State: [start ms, tripped, previously on].
  final Map<String, List<double>> _solS = {};

  double _solenoidHoldDuty(Node node, BlockDefinition def) {
    final hd = _pNum(node, def, 'hold_current') * _pNum(node, def, 'coil_r') / _pNum(node, def, 'supply_v');
    return hd.clamp(0.0, 1.0);
  }

  Map<String, Object> _solenoid(Node node, BlockDefinition def) {
    final on = _bool(_input(node, def, 'on', _param(node, def, 'on_default') as bool? ?? false));
    final pin = _pNum(node, def, 'drv_pin').toInt();
    final st = _solS.putIfAbsent(node.id, () => [0.0, 0.0, 0.0]);
    if (!on) {
      st[0] = 0;
      st[1] = 0;
      st[2] = 0;
      pwmDuty[pin] = 0.0;
      return {'duty': 0.0, 'tripped': false};
    }
    final now = timeMs.toDouble();
    if (st[2] == 0.0) {
      st[2] = 1.0;
      st[0] = now;
      st[1] = 0.0;
    }
    final el = now - st[0];
    if (st[1] == 0.0 && el > _pNum(node, def, 'max_on_ms')) st[1] = 1.0;
    final d = st[1] == 1.0 ? 0.0 : (el < _pNum(node, def, 'pull_ms') ? 1.0 : _solenoidHoldDuty(node, def));
    pwmDuty[pin] = d * 100.0;
    return {'duty': d, 'tripped': st[1] == 1.0};
  }

  /// Last line drawn by an oled_text or tft_text block (text from column 0), keyed by node id.
  final Map<String, String> displayText = {};

  /// NeoPixel colours per node: count × [r, g, b].
  final Map<String, List<int>> _neoPix = {};

  /// Colour of pixel [index] of a neopixel block ([0, 0, 0] if none).
  List<int> pixelColor(String nodeId, int index) {
    final p = _neoPix[nodeId];
    if (p == null || index < 0 || index * 3 + 2 >= p.length) return [0, 0, 0];
    return p.sublist(index * 3, index * 3 + 3);
  }

  /// DHT11 (type 11) reads whole degrees and whole %RH; DHT22 (type 22) reads 0.1 steps. Held on failure.
  final Map<String, List<double>> _dhtS = {};

  Map<String, Object> _dht(Node node, BlockDefinition def) {
    final dht22 = _pNum(node, def, 'type').toInt() == 22;
    final st = _dhtS.putIfAbsent(node.id, () => [0.0, 0.0]);
    final ok = inputs.dhtOk;
    if (ok) {
      double q(double v) => dht22 ? (v * 10).round() / 10 : v.roundToDouble();
      st[0] = q(inputs.dht['t'] ?? 25.0);
      st[1] = q(inputs.dht['h'] ?? 50.0);
    }
    return {'temp': st[0], 'hum': st[1], 'ok': ok};
  }

  /// Text line of an OLED (width 21 characters) or TFT (width 10 characters at size 2): label + value from [col].
  Map<String, Object> _text(Node node, BlockDefinition def, int width) {
    final v = _num(_input(node, def, 'value', _pNum(node, def, 'value_default')), 0);
    final label = _param(node, def, 'label') as String? ?? '';
    final col = _pNum(node, def, 'col').toInt();
    final dec = _pNum(node, def, 'decimals').toInt();
    final full = '$label${v.toStringAsFixed(dec)}';
    final room = width - col;
    final cut = full.length > room ? full.substring(0, room) : full;
    displayText[node.id] = ' ' * col + cut;
    return {};
  }

  /// NeoPixel: sets one pixel of the strip from r, g, b (0 to 255); other pixels stay off.
  Map<String, Object> _neo(Node node, BlockDefinition def) {
    final count = _pNum(node, def, 'count').toInt();
    final idx = _pNum(node, def, 'index').toInt();
    int ch(String c) => _num(_input(node, def, c, _pNum(node, def, '${c}_default')), 0).clamp(0.0, 255.0).round();
    final px = _neoPix.putIfAbsent(node.id, () => List<int>.filled(count * 3, 0));
    if (idx >= 0 && idx < count) {
      px[idx * 3] = ch('r');
      px[idx * 3 + 1] = ch('g');
      px[idx * 3 + 2] = ch('b');
    }
    return {};
  }

  /// MPU-6050 read: 16-bit raw values quantised with the selected range (LSB = 32768 ÷ range), clamped to int16.
  /// State: [ax, ay, az, gx, gy, gz] kept when an I2C read fails.
  final Map<String, List<double>> _imuS = {};

  Map<String, Object> _imu(Node node, BlockDefinition def) {
    final accelG = _pNum(node, def, 'accel_g');
    final gyroDps = _pNum(node, def, 'gyro_dps');
    final st = _imuS.putIfAbsent(node.id, () => [0.0, 0.0, 1.0, 0.0, 0.0, 0.0]);
    final ok = inputs.imuOk;
    if (ok) {
      final keys = ['ax', 'ay', 'az', 'gx', 'gy', 'gz'];
      for (var i = 0; i < 6; i++) {
        final lsb = i < 3 ? 32768.0 / accelG : 32768.0 / gyroDps;
        final v = inputs.imu[keys[i]] ?? (i == 2 ? 1.0 : 0.0);
        final raw = (v * lsb).round().clamp(-32768, 32767);
        st[i] = raw / lsb;
      }
    }
    return {'ax': st[0], 'ay': st[1], 'az': st[2], 'gx': st[3], 'gy': st[4], 'gz': st[5], 'ok': ok};
  }

  /// ESC (brushless motor controller) as a servo pulse 1000..2000 µs. While not enabled, or during the arming
  /// time after enabling, the minimum pulse is sent; the throttle (0..1) is ignored until armed.
  /// State: [enable time ms, armed, previously enabled].
  final Map<String, List<double>> _escS = {};

  Map<String, Object> _esc(Node node, BlockDefinition def) {
    final thr = _num(_input(node, def, 'throttle', _pNum(node, def, 'throttle_default')), 0).clamp(0.0, 1.0);
    final en = _bool(_input(node, def, 'enable', _param(node, def, 'enable_default') as bool? ?? false));
    final minUs = _pNum(node, def, 'min_us'), maxUs = _pNum(node, def, 'max_us');
    final st = _escS.putIfAbsent(node.id, () => [0.0, 0.0, 0.0]);
    double pulse;
    if (!en) {
      st[1] = 0;
      st[2] = 0;
      pulse = minUs;
    } else {
      final now = timeMs.toDouble();
      if (st[2] == 0.0) {
        st[2] = 1.0;
        st[0] = now;
        st[1] = 0.0;
      }
      if (st[1] == 0.0 && now - st[0] >= _pNum(node, def, 'arm_ms')) st[1] = 1.0;
      pulse = st[1] == 1.0 ? minUs + thr * (maxUs - minUs) : minUs;
    }
    return {'pulse_us': pulse, 'armed': st[1] == 1.0};
  }

  /// Linear MPC for a 2-state SISO model: x' = A x + B u, y = C x (A row-major 2×2).
  /// Prediction y = F + G·U (impulse response g_m = C·A^(m-1)·B, free response F), cost
  /// Σ wq·(y_k − r)² + wr·u_k², solved by projected gradient with step 1/L, L = 2(wq·‖G‖²_F + wr).
  /// Only the first move is returned (receding horizon). Mirrors the generated C exactly.
  double _mpc1(Node node, BlockDefinition def) {
    final x0 = _num(_input(node, def, 'x0', _pNum(node, def, 'x0_default')), 0);
    final x1 = _num(_input(node, def, 'x1', _pNum(node, def, 'x1_default')), 0);
    final r = _num(_input(node, def, 'ref', _pNum(node, def, 'ref_default')), 0);
    final a = parseList(_param(node, def, 'a')) ?? const <double>[];
    final b = parseList(_param(node, def, 'b')) ?? const <double>[];
    final c = parseList(_param(node, def, 'c')) ?? const <double>[];
    final h = _pNum(node, def, 'horizon').toInt();
    final wq = _pNum(node, def, 'wq'), wr = _pNum(node, def, 'wr');
    final umin = _pNum(node, def, 'umin'), umax = _pNum(node, def, 'umax');
    final iters = _pNum(node, def, 'iters').toInt();
    if (a.length != 4 || b.length != 2 || c.length != 2 || h < 1 || h > 20 || iters < 1 ||
        umin >= umax || wq < 0 || wr < 0 || wq + wr <= 0) {
      return 0.0;
    }
    final g = List<double>.filled(h, 0.0);
    final fr = List<double>.filled(h, 0.0);
    var v0 = b[0], v1 = b[1];
    for (var m = 0; m < h; m++) {
      g[m] = c[0] * v0 + c[1] * v1;
      final n0 = a[0] * v0 + a[1] * v1, n1 = a[2] * v0 + a[3] * v1;
      v0 = n0;
      v1 = n1;
    }
    var f0 = x0, f1 = x1;
    for (var k = 0; k < h; k++) {
      final n0 = a[0] * f0 + a[1] * f1, n1 = a[2] * f0 + a[3] * f1;
      f0 = n0;
      f1 = n1;
      fr[k] = c[0] * f0 + c[1] * f1;
    }
    var sumsq = 0.0;
    for (var m = 1; m <= h; m++) {
      sumsq += (h - m + 1) * g[m - 1] * g[m - 1];
    }
    final lip = 2.0 * (wq * sumsq + wr);
    final step = lip > 0 ? 1.0 / lip : 0.0;
    double clampU(double u) => math.min(math.max(u, umin), umax);
    final u = List<double>.filled(h, 0.0);
    for (var it = 0; it < iters; it++) {
      final e = List<double>.filled(h, 0.0);
      for (var k = 0; k < h; k++) {
        var y = fr[k];
        for (var j = 0; j <= k; j++) {
          y += g[k - j] * u[j];
        }
        e[k] = y - r;
      }
      for (var j = 0; j < h; j++) {
        var gr = 0.0;
        for (var k = j; k < h; k++) {
          gr += g[k - j] * e[k];
        }
        gr = 2.0 * wq * gr + 2.0 * wr * u[j];
        u[j] = clampU(u[j] - step * gr);
      }
    }
    return u[0];
  }

  /// Peak of a radix-2 FFT over a window of N samples: strongest bin k >= 1, its frequency and amplitude.
  /// Frequencies are k·fs/N; an all-but-zero window reports 0 Hz. Held between windows.
  final Map<String, List<double>> _fftBuf = {};
  final Map<String, List<double>> _fftOut = {}; // [freq, amp]

  Map<String, Object> _fftPeak(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final n = _pNum(node, def, 'n').toInt();
    final out = _fftOut.putIfAbsent(node.id, () => [0.0, 0.0]);
    if (n < 8 || n > 64 || (n & (n - 1)) != 0) return {'freq': 0.0, 'amp': 0.0};
    final buf = _fftBuf.putIfAbsent(node.id, () => <double>[]);
    buf.add(x);
    if (buf.length >= n) {
      final ms = _sampleMs(node, def) ?? 1;
      final hann = _param(node, def, 'hann') as bool? ?? false;
      final re = List<double>.from(buf);
      final im = List<double>.filled(n, 0.0);
      if (hann) {
        for (var k = 0; k < n; k++) {
          re[k] *= 0.5 * (1.0 - math.cos(2.0 * math.pi * k / n));
        }
      }
      _fftInPlace(re, im);
      var best = -1.0;
      var bk = 1;
      for (var k = 1; k < n ~/ 2; k++) {
        final m = re[k] * re[k] + im[k] * im[k];
        if (m > best) {
          best = m;
          bk = k;
        }
      }
      // amplitude correction: 2/N for no window, 4/N for Hann (coherent gain 0.5)
      final amp = best > 0 ? (hann ? 4.0 : 2.0) * math.sqrt(best) / n : 0.0;
      out[1] = amp;
      out[0] = amp < 1e-9 ? 0.0 : bk * 1000.0 / (ms * n);
      buf.clear();
    }
    return {'freq': out[0], 'amp': out[1]};
  }

  /// In-place iterative radix-2 FFT (same steps as the generated C).
  void _fftInPlace(List<double> re, List<double> im) {
    final n = re.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final ang = -2.0 * math.pi / len;
      for (var i = 0; i < n; i += len) {
        for (var k = 0; k < len ~/ 2; k++) {
          final wr = math.cos(ang * k), wi = math.sin(ang * k);
          final a = i + k, b = a + len ~/ 2;
          final xr = re[b] * wr - im[b] * wi;
          final xi = re[b] * wi + im[b] * wr;
          re[b] = re[a] - xr;
          im[b] = im[a] - xi;
          re[a] += xr;
          im[a] += xi;
        }
      }
    }
  }

  /// Goertzel amplitude of one frequency over a window of N samples (state: count, s1, s2, amplitude).
  double _goertzel(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final st = _gzS.putIfAbsent(node.id, () => [0.0, 0.0, 0.0, 0.0]);
    final ms = _sampleMs(node, def) ?? 1;
    final c = 2.0 * math.cos(2.0 * math.pi * _pNum(node, def, 'freq') * ms / 1000.0);
    final s0 = x + c * st[1] - st[2];
    st[2] = st[1];
    st[1] = s0;
    st[0] += 1;
    final n = _pNum(node, def, 'n').toInt();
    if (st[0] >= n) {
      var power = st[1] * st[1] + st[2] * st[2] - c * st[1] * st[2];
      if (power < 0) power = 0;
      st[3] = 2.0 * math.sqrt(power) / n;
      st[0] = 0;
      st[1] = 0;
      st[2] = 0;
    }
    return st[3];
  }

  final Map<String, List<double>> _gzS = {}; // Goertzel state [count, s1, s2, amplitude]

  double _derivative(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final st = _dvS.putIfAbsent(node.id, () => [x, 0.0, 0.0]);
    if (st[2] == 0.0) {
      st[2] = 1.0;
      st[0] = x;
      st[1] = 0.0;
    } else {
      final dt = (_sampleMs(node, def) ?? 1) / 1000.0;
      final d = (x - st[0]) / dt;
      final al = dt / (_pNum(node, def, 'tau') + dt);
      st[1] += al * (d - st[1]);
      st[0] = x;
    }
    return _pNum(node, def, 'gain') * st[1];
  }

  double _stateSpace2(Node node, BlockDefinition def) {
    final u = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final st = _ssS.putIfAbsent(node.id, () => [0.0, 0.0]);
    final y = _pNum(node, def, 'c1') * st[0] + _pNum(node, def, 'c2') * st[1] + _pNum(node, def, 'd') * u;
    final n1 = _pNum(node, def, 'a11') * st[0] + _pNum(node, def, 'a12') * st[1] + _pNum(node, def, 'b1') * u;
    final n2 = _pNum(node, def, 'a21') * st[0] + _pNum(node, def, 'a22') * st[1] + _pNum(node, def, 'b2') * u;
    st[0] = n1;
    st[1] = n2;
    return y;
  }

  double _tfContinuous(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final coef = _tfCoef.putIfAbsent(node.id, () {
      final t = (_sampleMs(node, def) ?? 1) / 1000.0;
      final k = 2.0 / t, k2 = k * k;
      final n2 = _pNum(node, def, 'n2'), n1 = _pNum(node, def, 'n1'), n0 = _pNum(node, def, 'n0');
      final d2 = _pNum(node, def, 'd2'), d1 = _pNum(node, def, 'd1'), d0 = _pNum(node, def, 'd0');
      var a0 = d2 * k2 + d1 * k + d0;
      final a1 = 2.0 * d0 - 2.0 * d2 * k2;
      final a2 = d2 * k2 - d1 * k + d0;
      final b0 = n2 * k2 + n1 * k + n0;
      final b1 = 2.0 * n0 - 2.0 * n2 * k2;
      final b2 = n2 * k2 - n1 * k + n0;
      if (a0.abs() < 1e-12) a0 = 1.0;
      return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0];
    });
    final st = _tfS.putIfAbsent(node.id, () => [0.0, 0.0, 0.0, 0.0]);
    final y = coef[0] * x + coef[1] * st[0] + coef[2] * st[1] - coef[3] * st[2] - coef[4] * st[3];
    st[1] = st[0];
    st[0] = x;
    st[3] = st[2];
    st[2] = y;
    return y;
  }

  double _lqr2(Node node, BlockDefinition def) {
    final x1 = _num(_input(node, def, 'x1', _pNum(node, def, 'x1_default')), 0);
    final x2 = _num(_input(node, def, 'x2', _pNum(node, def, 'x2_default')), 0);
    final r = _num(_input(node, def, 'r', _pNum(node, def, 'r_default')), 0);
    var u = _pNum(node, def, 'kr') * r - _pNum(node, def, 'k1') * x1 - _pNum(node, def, 'k2') * x2;
    final hi = _pNum(node, def, 'umax'), lo = _pNum(node, def, 'umin');
    if (u > hi) u = hi;
    if (u < lo) u = lo;
    return u;
  }

  double _fir(Node node, BlockDefinition def) {
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    final h = _firX.putIfAbsent(node.id, () => List<double>.filled(4, 0.0)); // newest first
    h[3] = h[2];
    h[2] = h[1];
    h[1] = h[0];
    h[0] = x;
    return _pNum(node, def, 'b0') * h[0] + _pNum(node, def, 'b1') * h[1] +
        _pNum(node, def, 'b2') * h[2] + _pNum(node, def, 'b3') * h[3];
  }

  bool _edge(Node node, BlockDefinition def) {
    final cur = _bool(_input(node, def, 'in', _param(node, def, 'in_default') as bool? ?? false));
    final prev = _edgePrev[node.id] ?? false;
    final rising = (_param(node, def, 'mode') as String? ?? 'rising') == 'rising';
    _edgePrev[node.id] = cur;
    return rising ? (cur && !prev) : (!cur && prev);
  }

  double _movingAverage(Node node, BlockDefinition def) {
    final n = (_param(node, def, 'window') as num).toInt();
    final buf = _maBuf.putIfAbsent(node.id, () => List<double>.filled(n, 0.0));
    var idx = _maIdx[node.id] ?? 0;
    var sum = _maSum[node.id] ?? 0.0;
    final x = _num(_input(node, def, 'in', _pNum(node, def, 'in_default')), 0);
    sum -= buf[idx];
    buf[idx] = x;
    sum += x;
    idx = (idx + 1) % n;
    _maIdx[node.id] = idx;
    _maSum[node.id] = sum;
    return sum / n;
  }

  bool _hysteresis(Node node, BlockDefinition def) {
    final v = _num(_input(node, def, 'value', _pNum(node, def, 'value_default')), 0);
    final sp = _pNum(node, def, 'setpoint');
    final band = _pNum(node, def, 'band');
    final heat = (_param(node, def, 'mode') as String? ?? 'heat') == 'heat';
    final prev = outputs[node.id]?['out'] == true;
    if (v < sp - band / 2.0) return heat;
    if (v > sp + band / 2.0) return !heat;
    return prev;
  }

  double _pid(Node node, BlockDefinition def) {
    final ms = _sampleMs(node, def) ?? 1;
    final dt = ms / 1000.0;
    final pv = _num(_input(node, def, 'pv', _pNum(node, def, 'pv_default')), 0);
    final sp = _num(_input(node, def, 'sp', _pNum(node, def, 'sp_default')), 0);
    final kp = _pNum(node, def, 'kp'), ki = _pNum(node, def, 'ki'), kd = _pNum(node, def, 'kd');
    final lo = _pNum(node, def, 'out_min'), hi = _pNum(node, def, 'out_max');
    final e = sp - pv;
    final integ = _pidI[node.id] ?? 0.0;
    final d = (e - (_pidPrev[node.id] ?? 0.0)) / dt;
    _pidPrev[node.id] = e;
    final u = kp * e + integ + kd * d;
    if (u > hi) return hi;
    if (u < lo) return lo;
    _pidI[node.id] = integ + ki * e * dt;
    return u;
  }

  bool _clockOutput(Node node, BlockDefinition def, int dtMs) {
    final freq = _pNum(node, def, 'frequency');
    final duty = _pNum(node, def, 'duty');
    final st = _clock.putIfAbsent(node.id, () => _ClockState(false, timeMs - dtMs));
    final periodMs = 1000.0 / freq;
    final onMs = periodMs * duty / 100.0;
    final offMs = periodMs * (100.0 - duty) / 100.0;
    final need = st.on ? onMs : offMs;
    if (timeMs - st.lastToggle >= need) {
      st.on = !st.on;
      st.lastToggle = timeMs;
    }
    return st.on;
  }

  double _math(Node node, BlockDefinition def) {
    final op = _param(node, def, 'op') as String? ?? def.sim.params['op'] as String;
    final a = _num(_input(node, def, 'a', 0), 0);
    switch (def.id) {
      case 'abs':
        return _num(_input(node, def, 'in', 0), 0).abs();
      case 'gain':
        return _num(_input(node, def, 'in', 0), 0) * _pNum(node, def, 'k');
      case 'map':
        final x = _num(_input(node, def, 'x', 0), 0);
        final inMin = _pNum(node, def, 'in_min');
        final inMax = _pNum(node, def, 'in_max');
        final outMin = _pNum(node, def, 'out_min');
        final outMax = _pNum(node, def, 'out_max');
        if (inMax == inMin) return outMin;
        return (x - inMin) * (outMax - outMin) / (inMax - inMin) + outMin;
      case 'minmax':
        final b = _num(_input(node, def, 'b', _pNum(node, def, 'b_default')), 0);
        return op == 'max' ? (a > b ? a : b) : (a < b ? a : b);
    }
    final b = _num(_input(node, def, 'b', _pNum(node, def, 'b_default')), 0);
    switch (op) {
      case 'add':
        return a + b;
      case 'sub':
        return a - b;
      case 'mul':
        return a * b;
      case 'div':
        return b == 0 ? 0 : a / b;
    }
    throw SimulationError('unsupported math op $op');
  }

  /// Comparison blocks return bool.
  bool compare(Node node, BlockDefinition def) {
    final op = _param(node, def, 'op') as String;
    final a = _num(_input(node, def, 'a', 0), 0);
    final b = _num(_input(node, def, 'b', _pNum(node, def, 'b_default')), 0);
    switch (op) {
      case 'gt':
        return a > b;
      case 'lt':
        return a < b;
      case 'ge':
        return a >= b;
      case 'le':
        return a <= b;
      case 'eq':
        return a == b;
      case 'ne':
        return a != b;
    }
    throw SimulationError('unsupported comparison $op');
  }

  /// Language the project targets (the simulator itself is language-independent).
  Lang get lang => _lang;
}

class _ClockState {
  bool on;
  int lastToggle;
  _ClockState(this.on, this.lastToggle);
}
