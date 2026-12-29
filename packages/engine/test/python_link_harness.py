"""Runs a generated Raspberry Pi link program against fake smbus2 / pyserial modules.

Usage: python3 python_link_harness.py <i2c|uart|noslave> <generated.py>
Exits non-zero on the first failed check. Used by test/multiboard_python_test.dart.
"""
import importlib.util
import sys
import time as _time
import types

mode, path = sys.argv[1], sys.argv[2]
now = [0.0]
_time.monotonic = lambda: now[0]

# ---- fake smbus2 ----
class Msg:
    def __init__(self, kind, addr, data):
        self.kind, self.addr, self.data = kind, addr, list(data)

    def __iter__(self):
        return iter(self.data)

    def __bytes__(self):
        return bytes(self.data)

class I2cMsg:
    @staticmethod
    def write(addr, buf):
        return Msg('w', addr, buf)

    @staticmethod
    def read(addr, n):
        return Msg('r', addr, [0] * n)

SENT = bytearray()          # every byte written to the slave, in order
PENDING = bytearray()       # what the fake slave will answer on the next read
BUS_DOWN = [mode == 'noslave']

class SMBus:
    def __init__(self, bus):
        assert bus == 1, 'Raspberry Pi I2C bus is 1'

    def i2c_rdwr(self, m):
        if BUS_DOWN[0]:
            raise OSError(121, 'Remote I/O error')
        if m.kind == 'w':
            SENT.extend(bytes(m.data))
            return
        chunk = bytes(PENDING[:len(m.data)])
        del PENDING[:len(chunk)]
        m.data = list(chunk) + [0xFF] * (len(m.data) - len(chunk))  # slave pads short replies

smbus = types.ModuleType('smbus2')
smbus.SMBus = SMBus
smbus.i2c_msg = I2cMsg
sys.modules['smbus2'] = smbus

# ---- fake pyserial ----
UART_OUT = bytearray()
UART_IN = bytearray()

class Serial:
    def __init__(self, port, baud, timeout=0):
        assert port == '/dev/serial0' and baud == 115200

    @property
    def in_waiting(self):
        return len(UART_IN)

    def read(self, n):
        out = bytes(UART_IN[:n])
        del UART_IN[:n]
        return out

    def write(self, b):
        UART_OUT.extend(b)
        return len(b)

serial_mod = types.ModuleType('serial')
serial_mod.Serial = Serial
sys.modules['serial'] = serial_mod

# ---- load and run the generated program ----
spec = importlib.util.spec_from_file_location('generated', path)
prog = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prog)

def check(cond, msg):
    if not cond:
        print('FAIL', mode, msg)
        sys.exit(1)

if mode == 'uart':
    UART_IN.extend(b'SENS|7.5\n')
else:
    PENDING.extend(b'SENS|12.5\n')

prog.setup()
for _ in range(40):
    now[0] += 10
    prog.loop()

if mode == 'uart':
    check(prog.mb_rx_num('SENS') == 7.5, 'uart receive: %r' % prog.mb_rx_num('SENS'))
    check(b'SPD|' in UART_OUT and b'CMD|RUN\n' in UART_OUT, 'uart send: %r' % bytes(UART_OUT))
elif mode == 'i2c':
    check(prog.mb_rx_num('SENS') == 12.5, 'i2c receive: %r' % prog.mb_rx_num('SENS'))
    check(b'SPD|' in SENT and b'CMD|RUN\n' in SENT, 'i2c send: %r' % bytes(SENT))
    check(b'\xff' not in bytes(SENT), 'padding leaked into a frame')
elif mode == 'noslave':
    # No slave on the bus: the program must keep running without raising.
    check(prog.mb_rx_num('SENS') == 0.0, 'no-slave receive should default to 0')
else:
    print('unknown mode', mode)
    sys.exit(2)
print('OK', mode)
