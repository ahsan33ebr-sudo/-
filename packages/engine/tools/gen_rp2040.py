#!/usr/bin/env python3
"""Generates board packages for Raspberry Pi Pico (RP2040) and Pico 2 (RP2350).

Source of truth: the installed core rp2040:rp2040 6.5.0 (variants/rpipico*/pins_arduino.h,
boards.txt). Pin rule: the Pico-family header exposes GP0-GP22 and GP26-GP28 (26 GPIO).
GP25 is the onboard LED. GP23, GP24 and GP29 are internal and not in the package. GP25 is the onboard LED and is listed as a digital pin.
"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'boards')
HEADER_GPIO = list(range(0, 23)) + [25, 26, 27, 28]
ADC = {26: 'A0', 27: 'A1', 28: 'A2'}
# Default bus pins, from variants/rpipico*/pins_arduino.h
I2C = {4: 'I2C0 SDA', 5: 'I2C0 SCL', 26: 'I2C1 SDA', 27: 'I2C1 SCL'}
SPI = {16: 'SPI0 MISO', 17: 'SPI0 CS', 18: 'SPI0 SCK', 19: 'SPI0 MOSI',
       12: 'SPI1 MISO', 13: 'SPI1 CS', 14: 'SPI1 SCK', 15: 'SPI1 MOSI'}
UART = {0: 'UART0 TX', 1: 'UART0 RX', 8: 'UART1 TX', 9: 'UART1 RX'}

def pin(g):
    name = f'GP{g}'
    if g in ADC:
        name += f' ({ADC[g]})'
    if g == 25:
        name += ' (LED)'
    kinds = ['digital', 'interrupt', 'pwm']
    if g in ADC:
        kinds.append('analogIn')
    if g in I2C:
        kinds.append('i2c')
    if g in SPI:
        kinds.append('spi')
    if g in UART:
        kinds.append('uart')
    return {'name': name, 'code': g, 'kinds': kinds}

def upload(phone_pico2):
    return {
        'method': 'uf2',
        'tool': 'UF2 mass storage (hold BOOTSEL, copy .uf2) or picotool',
        'programmer': 'picotool',
        'baud': 0,
        'phone_uploadable': False,
        'phone_note_fa': ('آپلود مستقیم از گوشی انجام نمی‌شود. فایل .uf2 را در کامپیوتر دانلود کنید؛ '
                          'دکمهٔ BOOTSEL را نگه دارید، برد را با USB وصل کنید و فایل را روی درایو RPI-RP2 کپی کنید. '
                          'یا با picotool یا Arduino IDE آپلود کنید.'),
        'phone_note_en': ('Direct phone upload is not possible. Download the .uf2 file on a computer, hold BOOTSEL, '
                          'connect the board by USB and copy the file to the RPI-RP2 drive. '
                          'Or upload with picotool or Arduino IDE.'),
    }

BOARDS = [
    {
        'id': 'rpipico',
        'name_fa': 'Raspberry Pi Pico (RP2040)',
        'name_en': 'Raspberry Pi Pico (RP2040)',
        'mcu': 'RP2040 (dual Cortex-M0+, 133 MHz)',
        'flash_bytes': 2093056,   # core default: 2 MB, no filesystem; max program size
        'ram_bytes': 270336,      # 264 KiB SRAM (RP2040 datasheet)
        'fqbn': 'rp2040:rp2040:rpipico',
        'pico2': False,
    },
    {
        'id': 'rpipico2',
        'name_fa': 'Raspberry Pi Pico 2 (RP2350)',
        'name_en': 'Raspberry Pi Pico 2 (RP2350)',
        'mcu': 'RP2350A (dual Cortex-M33 / Hazard3 RISC-V, 150 MHz)',
        'flash_bytes': 4186112,   # core default: 4 MB, no filesystem; max program size
        'ram_bytes': 532480,      # 520 KiB SRAM (RP2350 datasheet)
        'fqbn': 'rp2040:rp2040:rpipico2',
        'pico2': True,
    },
]

def main():
    for b in BOARDS:
        pins = [pin(g) for g in HEADER_GPIO]
        pkg = {
            'id': b['id'],
            'name_fa': b['name_fa'],
            'name_en': b['name_en'],
            'family': 'rp2040',
            'mcu': b['mcu'],
            'voltage': 3.3,
            'flash_bytes': b['flash_bytes'],
            'ram_bytes': b['ram_bytes'],
            'led_pin': 25,
            'pins': pins,
            'upload': upload(b['pico2']),
            'compiler': {'fqbn': b['fqbn']},
        }
        with open(os.path.join(ROOT, b['id'] + '.json'), 'w', encoding='utf-8') as f:
            json.dump(pkg, f, ensure_ascii=False, indent=2)
            f.write('\n')
        print('wrote', b['id'], len(pins), 'pins')

if __name__ == '__main__':
    main()
