#!/usr/bin/env python3
"""Writes the Raspberry Pi 4 and 5 board packages (staging, not yet wired into boards/).

The 40-pin header is the same on Pi 4 and Pi 5. Pins are BCM numbers.
Hardware PWM is on BCM 12, 13, 18, 19. I2C1 is BCM 2/3, UART0 is BCM 14/15, SPI0 is BCM 7-11.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))

HEADER = {
    1: ('3V3', None), 2: ('5V', None), 3: ('GPIO2', 2), 4: ('5V', None), 5: ('GPIO3', 3),
    6: ('GND', None), 7: ('GPIO4', 4), 8: ('GPIO14', 14), 9: ('GND', None), 10: ('GPIO15', 15),
    11: ('GPIO17', 17), 12: ('GPIO18', 18), 13: ('GPIO27', 27), 14: ('GND', None), 15: ('GPIO22', 22),
    16: ('GPIO23', 23), 17: ('3V3', None), 18: ('GPIO24', 24), 19: ('GPIO10', 10), 20: ('GND', None),
    21: ('GPIO9', 9), 22: ('GPIO25', 25), 23: ('GPIO11', 11), 24: ('GPIO8', 8), 25: ('GND', None),
    26: ('GPIO7', 7), 27: ('ID_SD', None), 28: ('ID_SC', None), 29: ('GPIO5', 5), 30: ('GND', None),
    31: ('GPIO6', 6), 32: ('GPIO12', 12), 33: ('GPIO13', 13), 34: ('GND', None), 35: ('GPIO19', 19),
    36: ('GPIO16', 16), 37: ('GPIO26', 26), 38: ('GPIO20', 20), 39: ('GND', None), 40: ('GPIO21', 21),
}
PWM = {12, 13, 18, 19}


def pins():
    out = []
    for phys, (name, bcm) in HEADER.items():
        if bcm is None:
            continue
        kinds = ['digital', 'interrupt']
        if bcm in PWM:
            kinds.append('pwm')
        if bcm in (2, 3):
            kinds.append('i2c')
        if bcm in (14, 15):
            kinds.append('uart')
        if bcm in (7, 8, 9, 10, 11):
            kinds.append('spi')
        out.append({'name': name, 'code': bcm, 'physical': phys, 'kinds': kinds})
    return out


BOARDS = [
    dict(id='rpi4', name='Raspberry Pi 4 Model B', mcu='Broadcom BCM2711 (quad Cortex-A72, 1.5 GHz)', ram=[1, 2, 4, 8]),
    dict(id='rpi5', name='Raspberry Pi 5', mcu='Broadcom BCM2712 (quad Cortex-A76, 2.4 GHz)', ram=[4, 8, 16]),
]


def build(b):
    return {
        'id': b['id'],
        'name_fa': b['name'],
        'name_en': b['name'],
        'family': 'sbc_raspberry_pi',
        'mcu': b['mcu'],
        'voltage': 3.3,
        'flash_bytes': None,
        'ram_bytes': None,
        'led_pin': None,
        'memory_note_en': 'Program storage is the SD card, so no flash limit applies. RAM depends on the model: '
                          + ', '.join(str(r) for r in b['ram'][:-1]) + ' or ' + str(b['ram'][-1]) + ' GB. Check the model you have.',
        'memory_note_fa': 'حافظهٔ برنامه کارت SD است، پس حد فلش ندارد. RAM به مدل بستگی دارد: '
                          + '، '.join(str(r) for r in b['ram'][:-1]) + ' یا ' + str(b['ram'][-1]) + ' گیگابایت. مدل خود را بررسی کنید.',
        'pins': pins(),
        'runtime': 'python3',
        'upload': {
            'method': 'ssh',
            'tool': 'scp over SSH, then python3 on the board',
            'programmer': 'ssh',
            'phone_uploadable': False,
            'phone_note_en': ('Upload needs an SSH connection to the board on the same network. A phone can do this '
                              'only with an SSH app and a network that reaches the board. The program is copied as a '
                              '.py file and run with python3.'),
            'phone_note_fa': ('آپلود به برد با SSH و روی همان شبکه انجام می‌شود. برای گوشی باید یک برنامهٔ SSH و شبکه‌ای '
                              'داشته باشید که برد را ببیند. برنامه به‌صورت فایل .py کپی و با python3 اجرا می‌شود.'),
        },
        'compiler': {
            'fqbn': None,
            'runtime': 'python3',
            'note': 'No compile step. Block code is generated as Python 3 and checked with python3 -m py_compile on the board.',
        },
        'static_status': ('Package written. Pin map checked against the 40-pin header. Not hardware-tested. '
                          'The C++ compile matrix does not apply to this runtime.'),
    }


def main():
    for b in BOARDS:
        d = build(b)
        path = os.path.join(HERE, b['id'] + '.json')
        with open(path, 'w', encoding='utf-8') as f:
            json.dump(d, f, ensure_ascii=False, indent=1)
        print('wrote', path, len(d['pins']), 'pins')


if __name__ == '__main__':
    main()
