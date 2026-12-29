#!/usr/bin/env python3
"""Creates one smoke-test project per block (block with default params, required inputs fed by a
constant / digital-in source). Output: projects/smoke/<block>.json"""
import json, os, glob
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, '..', '..', 'projects', 'smoke')
os.makedirs(OUT, exist_ok=True)
DIG = [2, 4, 7, 8, 12, 13, 3, 5, 6, 9, 10, 11]   # free digital pins (ordered)
PWM = [3, 5, 6, 9, 10, 11]
ANA = [0, 1, 2, 3, 4, 5]
blocks = {}
for f in glob.glob(os.path.join(ROOT, 'blocks', '*.json')):
    d = json.load(open(f, encoding='utf-8'))
    blocks[d['id']] = d
for bid, d in sorted(blocks.items()):
    nodes, wires = [], []
    params = {}
    dig_iter = iter(DIG); ana_iter = iter(ANA); pwm_iter = iter(PWM)
    for p in d['params']:
        if p['kind'] == 'pin':
            if p.get('pin_type') == 'pwm': params[p['name']] = next(pwm_iter)
            elif p.get('pin_type') == 'analogIn': params[p['name']] = next(ana_iter)
            else: params[p['name']] = next(dig_iter)
    # Ensure the chosen pin number is not reused by the feeder nodes below.
    for n_idx, i in enumerate(d['inputs']):
        if not i.get('required', True):
            continue
        if i['type'] == 'bool':
            free = [x for x in DIG if x not in params.values()]
            src = {'id': f'src_{i["name"]}', 'block': 'digital_in', 'params': {'pin': free[0]}}
            nodes.append(src)
            wires.append({'from': [src['id'], 'value'], 'to': ['under_test', i['name']]})
        else:
            src = {'id': f'src_{i["name"]}', 'block': 'constant', 'params': {'value': 2.5}}
            nodes.append(src)
            wires.append({'from': [src['id'], 'value'], 'to': ['under_test', i['name']]})
    under = {'id': 'under_test', 'block': bid, 'params': params}
    proj = {'board': 'arduino_uno', 'lang': 'cpp', 'nodes': [under] + nodes, 'wires': wires}
    json.dump(proj, open(os.path.join(OUT, f'{bid}.json'), 'w', encoding='utf-8'), indent=2)
print('wrote', len(blocks), 'projects')
