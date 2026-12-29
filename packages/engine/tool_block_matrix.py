#!/usr/bin/env python3
"""Compiles the per-board code produced by bin/mbmatrix.dart with each board's own FQBN.

Usage: python3 tool_block_matrix.py <matrixDir> <boardId> [<boardId> ...]
Reads <matrixDir>/manifest.json, compiles every valid entry with arduino-cli, and writes
<matrixDir>/results.json with one status per (board, project): compiled / compile_error / invalid.
"""
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

CLI = os.environ.get('ARDUINO_CLI', '/home/user/tools/arduino-cli')
ROOT = os.path.dirname(os.path.abspath(__file__))

def fqbn_of(board):
    with open(os.path.join(ROOT, 'boards', board + '.json'), encoding='utf-8') as f:
        return json.load(f)['compiler']['fqbn']

def compile_one(entry, fqbn):
    ino = entry['code']
    sketch_dir = os.path.dirname(ino)
    # arduino-cli needs the .ino inside a folder with the same name
    name = entry['name']
    sk = os.path.join(sketch_dir, 'sketch', name)
    os.makedirs(sk, exist_ok=True)
    with open(ino, encoding='utf-8') as src, open(os.path.join(sk, name + '.ino'), 'w', encoding='utf-8') as dst:
        dst.write(src.read())
    p = subprocess.run([CLI, 'compile', '--fqbn', fqbn, sk], capture_output=True, text=True, timeout=900)
    out = p.stdout + p.stderr
    size = None
    for line in out.splitlines():
        if line.startswith('Sketch uses'):
            size = line
    err = None
    if p.returncode != 0:
        lines = [l for l in out.splitlines() if 'error' in l.lower()]
        err = (lines[0] if lines else out.strip().splitlines()[-1] if out.strip() else 'unknown')[:300]
    return {'status': 'compiled' if p.returncode == 0 else 'compile_error', 'size': size, 'error': err}

def main():
    mdir, boards = sys.argv[1], sys.argv[2:]
    manifest = json.load(open(os.path.join(mdir, 'manifest.json'), encoding='utf-8'))
    jobs = [e for e in manifest if e['board'] in boards]
    results = []
    for e in jobs:
        if not e['valid'] or not e['code']:
            results.append({'board': e['board'], 'name': e['name'], 'status': 'invalid', 'error': ','.join(e['errors'])})
    todo = [e for e in jobs if e['valid'] and e['code']]
    fq = {b: fqbn_of(b) for b in boards}
    def run(e):
        r = compile_one(e, fq[e['board']])
        return {'board': e['board'], 'name': e['name'], **r}
    with ThreadPoolExecutor(max_workers=int(os.environ.get("MX_JOBS", "1"))) as ex:
        for r in ex.map(run, todo):
            print(r['board'], r['name'], r['status'], r.get('size') or r.get('error'), flush=True)
            results.append(r)
    json.dump(results, open(os.path.join(mdir, 'results.json'), 'w'), indent=1)
    for b in boards:
        rs = [r for r in results if r['board'] == b]
        ok = sum(1 for r in rs if r['status'] == 'compiled')
        print(f'SUMMARY {b}: compiled {ok}/{len(rs)}', flush=True)

if __name__ == '__main__':
    main()
