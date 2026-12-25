#!/usr/bin/env python3
# Estimated Cortex-M4 cycles of the engine on the benchmark positions, as
# a check on instruction counts: loads and stores take longer than other
# instructions (ldr/str 2, ldm/stm 1 + one a register, ldrd/strd 3,
# multiply-accumulate 2), a taken branch 3, the rest 1. A model, not a
# measurement: the calculator's flash and RAM wait states are not in it.
#
#   python3 tests/cycles.py [depth] [build_dir]
import os, sys, re, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bench import *

depth = int(sys.argv[1]) if len(sys.argv) > 1 else 5
bdir = sys.argv[2] if len(sys.argv) > 2 else None
if bdir:
    from match import symbols_of
    e = Engine(open(os.path.join(bdir, 'chess.bin'), 'rb').read(),
               symbols_of(os.path.join(bdir, 'chess.o')), count=False)
    obj = os.path.join(bdir, 'chess.o')
else:
    e = Engine(count=False)
    obj = os.path.join(ROOT, 'build', 'chess.o')

cost, branch = {}, set()
for line in subprocess.check_output(['arm-none-eabi-objdump', '-d', obj]).decode().splitlines():
    m = re.match(r'\s*([0-9a-f]+):\s+(?:[0-9a-f]{4}\s?){1,2}\s+(\S+)\s*(.*)', line)
    if not m:
        continue
    a, op, args = int(m.group(1), 16), m.group(2), m.group(3)
    base = re.sub(r'(eq|ne|cs|cc|hs|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le|al)?(\.w|\.n)?$', '', op)
    c = 1
    if base in ('ldm', 'ldmia', 'stm', 'stmia', 'push', 'pop', 'stmdb', 'ldmdb'):
        regs = args[args.find('{') + 1:args.find('}')]
        n = 0
        for part in regs.split(','):
            part = part.strip()
            if '-' in part:
                x, y = part.split('-')
                n += int(y[1:]) - int(x[1:]) + 1 if x[1:].isdigit() and y[1:].isdigit() else 2
            elif part:
                n += 1
        c = 1 + n
        if base == 'pop' and 'pc' in regs:
            branch.add(a)
    elif base in ('ldrd', 'strd'):
        c = 3
    elif base.startswith('ldr') or base.startswith('str'):
        c = 2
    elif base in ('mla', 'mls', 'smull', 'umull', 'smlal', 'umlal'):
        c = 2
    elif base in ('udiv', 'sdiv'):
        c = 6
    if base in ('b', 'bl', 'bx', 'blx', 'cbz', 'cbnz') or (base.startswith('b') and len(base) <= 3 and base not in ('bic', 'bfc', 'bfi')):
        branch.add(a)
    cost[a] = c

tot = [0, 0]
prev = [None, 0]


def ins(mu, addr, size, ud):
    off = addr - CODE
    p, ps = prev
    if p is not None and p in branch and off != p + ps:
        tot[0] += 2                     # a taken branch refills the pipeline
    tot[0] += cost.get(off, 1)
    tot[1] += 1
    prev[0], prev[1] = off, size


e.hook(UC_HOOK_CODE, ins)
nodes = 0
for name, fen in POSITIONS:
    e.call('release_scratch')           # each search from a fresh table
    e.set_position(fen)
    _, n, _ = e.think(depth)
    nodes += n
print(f'depth {depth}: {nodes} nodes, {tot[1] / 1e6:.1f}M instructions, '
      f'{tot[0] / 1e6:.1f}M cycles (estimated), {tot[0] / nodes:.0f} a node')
