#!/usr/bin/env python3
"""Writes the Raspberry Pi 4 and 5 + MCP3008 board packages (staging).

The Raspberry Pi has no analog input. The MCP3008 is an external 10-bit SPI ADC with 8 single-ended
channels. The channels are listed as analogIn pins with code 0-7 (the channel number). They do not
share codes with the BCM GPIO pins. The SPI bus is SPI0 (BCM 7-11, CE0 used for the ADC).
Wiring rule: the Raspberry Pi GPIO pins are 3.3 V only. Use VDD = Vref = 3.3 V. A 5 V supply
on the MCP3008 would put 5 V on the DOUT pin, which can damage the Pi.
"""
import copy
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
NOTE_EN = ('External MCP3008 10-bit SPI ADC on SPI0 (CE0). Channels CH0-CH7 are analogIn pins. '
           'Wire VDD and Vref to 3.3 V: the Raspberry Pi GPIO are 3.3 V only and must not see 5 V. '
           'Do not select the 1.1 V internal reference; the MCP3008 has none. Needs spidev and SPI enabled.')
NOTE_FA = ('مبدل آنالوگ-به-دیجیتال خارجی MCP3008 (ده بیتی، SPI) روی SPI0 با CE0. کانال‌های CH0 تا CH7 '
           'پایهٔ analogIn هستند. VDD و Vref را روی ۳٫۳ ولت بگذارید: پایه‌های GPIO رزبری پای ۳٫۳ ولت هستند '
           'و نباید ۵ ولت ببینند. مرجع ۱٫۱ ولت داخلی را انتخاب نکنید؛ MCP3008 آن را ندارد. spidev و SPI لازم است.')


def build(src_name, dst_name, board_id, name):
    src = json.load(open(os.path.join(HERE, src_name), encoding='utf-8'))
    d = copy.deepcopy(src)
    d['id'] = board_id
    d['name_en'] = name + ' + MCP3008 ADC'
    d['name_fa'] = name + ' + MCP3008 ADC'
    d['memory_note_en'] = src['memory_note_en'] + ' ' + NOTE_EN
    d['memory_note_fa'] = src['memory_note_fa'] + ' ' + NOTE_FA
    d['static_status'] = ('Package written with an external MCP3008 ADC. Analog channels are analogIn pins. '
                          'Not hardware-tested.')
    d['pins'] = [p for p in d['pins']] + [
        {'name': 'CH%d' % ch, 'code': ch, 'physical': None, 'kinds': ['analogIn']} for ch in range(8)]
    json.dump(d, open(os.path.join(HERE, dst_name), 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
    print(dst_name, len(d['pins']), 'pins')


build('rpi4.json', 'rpi4_mcp3008.json', 'rpi4_mcp3008', 'Raspberry Pi 4 Model B')
build('rpi5.json', 'rpi5_mcp3008.json', 'rpi5_mcp3008', 'Raspberry Pi 5')
