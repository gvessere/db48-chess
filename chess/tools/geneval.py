#!/usr/bin/env python3
"""Generate src/evaldata.s: the evaluation tables of the engine.

  python3 tools/geneval.py

Edit the numbers here, not in src/evaldata.s.

PSQT holds, for each piece type (P N B R Q K) and each of the 64 squares
(rank 8 first, from White's side), the piece value plus its square bonus
for the middle game (mg) and for the end game (eg), packed in one word as
mg * 65536 + eg. Packed words can be added and subtracted like numbers:
the engine keeps the sum for the whole board (PSQS) and splits it again
in eval. Black pieces use the mirrored square (index xor 56) and count
negative.

CNT gives, for each piece code 0..15, what the piece adds to COUNTS:
game phase in byte 0 (White) or byte 1 (Black): 1 for a knight or a
bishop, 2 for a rook, 4 for a queen (24 with all pieces on the board),
and bishops in byte 2 (White) or byte 3 (Black), for the bishop pair.

ZSIDE is the hash key of "Black to move": the same mixing function as zx
in engine.s, worked out here once.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'src', 'evaldata.s')

MG_VALUE = [100, 320, 330, 500, 900, 0]
EG_VALUE = [120, 300, 320, 530, 950, 0]

# Middle game square bonuses, a8..h1, from White's side. Started from the
# classic simplified-evaluation tables, then tuned (Texel tuning) so that
# the evaluation predicts Stockfish's win probability on 1.1M quiet
# positions from DeepMind's ChessBench.
MG = {
    'P': [0, 0, 0, 0, 0, 0, 0, 0,
          52, 51, 51, 51, 51, 51, 51, 51,
          11, 11, 21, 33, 32, 22, 12, 12,
          4, 4, 6, 15, 27, 12, 7, 5,
          -9, -4, -9, 16, 12, -7, -6, -7,
          -5, -9, -9, -8, -1, -19, 6, -2,
          -6, -1, -14, -29, -17, 4, 19, -3,
          0, 0, 0, 0, 0, 0, 0, 0],
    'N': [-52, -40, -30, -30, -30, -30, -40, -51,
          -40, -20, 0, 0, 0, 0, -20, -40,
          -30, 0, 11, 17, 16, 11, 1, -29,
          -29, 7, 18, 29, 32, 22, 17, -26,
          -29, 0, 17, 23, 27, 19, 1, -25,
          -31, 1, 13, 15, 16, 18, 8, -28,
          -41, -21, -1, 1, 0, 0, -20, -38,
          -50, -37, -31, -31, -32, -29, -39, -50],
    'B': [-21, -10, -10, -10, -10, -10, -10, -20,
          -11, 0, 0, 0, 0, 0, 0, -10,
          -10, 1, 5, 11, 11, 8, 3, -2,
          -10, -1, 6, 13, 12, 7, -1, -9,
          -12, 0, 12, 12, 13, 12, 1, -12,
          -9, 9, 10, 15, 10, 9, 9, -9,
          -8, 9, 6, -5, -1, 1, 22, -9,
          -20, -8, -22, -12, -12, -25, -10, -21],
    'R': [0, 0, 0, 0, 0, 0, 0, 0,
          6, 12, 12, 12, 12, 11, 11, 6,
          -5, 1, 1, 1, 2, 2, 1, -4,
          -5, 0, 1, 1, 2, 1, 1, -4,
          -6, 0, 0, 1, 1, 1, 1, -4,
          -7, -1, -1, -1, 0, 0, 2, -4,
          -12, -1, -1, -2, -2, -1, 0, -8,
          -22, -12, -3, 9, 10, -2, -4, -16],
    'Q': [-21, -10, -10, -5, -5, -10, -10, -20,
          -11, -3, -1, 0, 0, 1, 0, -9,
          -11, 0, 5, 6, 5, 7, 3, -1,
          -6, -2, 4, 6, 6, 7, 3, 6,
          -4, -1, 4, 7, 7, 6, 6, -2,
          -11, 1, 5, 2, 3, 6, 6, -8,
          -11, -2, 3, -3, -1, 0, 0, -9,
          -20, -16, -16, -5, -10, -12, -11, -20],
    'K': [-30, -40, -40, -50, -50, -40, -40, -30,
          -30, -40, -40, -50, -50, -40, -40, -30,
          -30, -40, -40, -50, -50, -40, -40, -30,
          -30, -40, -40, -50, -50, -40, -40, -30,
          -20, -30, -30, -40, -41, -31, -30, -20,
          -10, -20, -21, -22, -22, -22, -20, -11,
          20, 20, 0, -10, -12, -3, 22, 21,
          19, 35, 23, -7, 8, -2, 47, 26],
}

# End game square bonuses, tuned the same way.
EG = {
    'P': [0, 0, 0, 0, 0, 0, 0, 0,
          97, 95, 95, 94, 93, 93, 94, 95,
          60, 59, 58, 57, 57, 57, 58, 58,
          30, 30, 27, 22, 22, 28, 30, 29,
          9, 10, 4, 5, 7, 5, 9, 8,
          -2, 4, -2, 3, 3, 0, 5, 1,
          2, 5, 3, -2, 1, 4, 7, -2,
          0, 0, 0, 0, 0, 0, 0, 0],
    'N': [-51, -40, -30, -30, -30, -30, -40, -51,
          -40, -20, 0, 0, 0, 0, -20, -40,
          -30, 0, 11, 16, 16, 11, 0, -30,
          -29, 6, 17, 23, 24, 18, 8, -28,
          -29, 0, 16, 22, 22, 16, 1, -28,
          -30, 5, 12, 15, 15, 12, 5, -29,
          -40, -20, 0, 5, 4, 0, -20, -39,
          -50, -41, -30, -30, -30, -30, -40, -50],
    'B': [-10, -5, -5, -5, -5, -5, -5, -10,
          -6, 0, 0, 0, 0, 0, 0, -5,
          -5, 0, 2, 5, 5, 3, 1, -3,
          -5, 2, 3, 7, 7, 3, 3, -4,
          -5, 0, 7, 7, 6, 6, 0, -5,
          -5, 5, 6, 8, 7, 6, 5, -5,
          -5, 1, 1, -1, 0, 0, 2, -5,
          -10, -5, -13, -6, -6, -8, -5, -10],
    'R': [1, 1, 0, 0, 0, 0, 0, 0,
          11, 13, 12, 13, 12, 11, 11, 11,
          0, 1, 1, 1, 1, 1, 0, 0,
          0, 0, 1, 1, 1, 0, 0, 0,
          0, 0, 0, 1, 1, 0, 0, 0,
          -1, -1, 0, 0, 0, 0, 0, 0,
          -2, -1, -1, 0, -1, -1, 0, -1,
          -13, -4, -1, 4, 2, -3, 0, -8],
    'Q': [-20, -10, -10, -5, -5, -10, -10, -20,
          -11, -1, 0, 0, 0, 1, 0, -10,
          -11, 0, 5, 5, 5, 6, 1, -7,
          -6, 0, 5, 5, 6, 6, 1, -2,
          -1, 0, 5, 6, 6, 6, 2, -4,
          -11, 4, 5, 5, 5, 7, 2, -9,
          -10, 0, 3, -1, 0, 0, 0, -10,
          -20, -11, -11, -9, -6, -11, -10, -20],
    'K': [-50, -39, -30, -20, -20, -30, -39, -50,
          -30, -19, -9, 0, 1, -9, -19, -29,
          -29, -8, 21, 31, 31, 21, -8, -29,
          -29, -9, 30, 40, 39, 30, -8, -29,
          -30, -9, 29, 39, 38, 29, -9, -30,
          -30, -10, 19, 27, 27, 17, -10, -30,
          -30, -29, -1, -1, -1, -1, -25, -30,
          -51, -30, -25, -33, -33, -32, -31, -51],
}

PHASE = {'N': 1, 'B': 1, 'R': 2, 'Q': 4}

# Levels: deepest iteration, evaluation noise in centipawns (low levels
# make mistakes on purpose), and time budget in seconds: no new iteration
# starts after half of it, the search stops at all of it.
LEVELS = [
    (1, 150, 10), (2, 80, 10), (3, 40, 10), (4, 15, 10),
    (40, 0, 2), (40, 0, 5), (40, 0, 10), (40, 0, 20), (40, 0, 40),
    (40, 0, 60),
]

M32 = 0xFFFFFFFF


def zx(idx):
    """The two 32-bit hash keys of entry idx (same as zx in engine.s)"""
    a = (idx * 0x9E3779B1) & M32
    a ^= a >> 16
    a = (a * 0x85EBCA6B) & M32
    a ^= a >> 13
    b = (idx * 0xC2B2AE35) & M32
    b ^= b >> 15
    b = (b * 0x27D4EB2F) & M32
    b ^= b >> 16
    return a, b


def main():
    out = ['@ ' + '=' * 76,
           '@  Evaluation tables. This file is made by tools/geneval.py: edit',
           '@  that script, not this file.',
           '@ ' + '=' * 76,
           '        .align 2']
    psqt = ['@ psqt: value + square bonus, mg * 65536 + eg, P N B R Q K, a8..h1',
            'psqt:']
    for t, name in enumerate('PNBRQK'):
        words = []
        for sq in range(64):
            mg = MG_VALUE[t] + MG[name][sq]
            eg = EG_VALUE[t] + EG[name][sq]
            words.append((mg * 65536 + eg) & M32)
        for i in range(0, 64, 8):
            psqt.append('        .word ' + ', '.join(f'0x{w:08X}'
                                                    for w in words[i:i + 8]))
    out.append('@ cnt: what each piece code adds to COUNTS (phase, bishops)')
    cnt = []
    for code in range(16):
        t = code & 7
        name = ' PNBRQK '[t] if 1 <= t <= 6 else ' '
        black = code & 8
        v = PHASE.get(name, 0) << (8 if black else 0)
        if name == 'B':
            v |= 1 << (24 if black else 16)
        cnt.append(v)
    out.append('cnt:')
    for i in range(0, 16, 8):
        out.append('        .word ' + ', '.join(f'0x{w:08X}'
                                                for w in cnt[i:i + 8]))
    z1, z2 = zx(2080)
    out.append('@ zside: the two hash keys of "Black to move" (zx of 2080)')
    out.append(f'zside:  .word 0x{z1:08X}, 0x{z2:08X}')
    out.append('@ lvltab: per level 1..10: deepest iteration, noise, seconds')
    out.append('lvltab:')
    for d, n, s in LEVELS:
        out.append(f'        .byte {d}, {n}, {s}, 0')
    # ltab: how two squares a, b (0x88) relate, at ltab0 + (a - b)
    lt = [0] * 239
    for a88 in [r * 16 + c for r in range(8) for c in range(8)]:
        for b88 in [r * 16 + c for r in range(8) for c in range(8)]:
            if a88 == b88:
                continue
            d = a88 - b88
            dr, dc = (a88 >> 4) - (b88 >> 4), (a88 & 7) - (b88 & 7)
            v = 0
            if abs(dr) == abs(dc):
                v |= 1
            if dr == 0 or dc == 0:
                v |= 2
            if sorted((abs(dr), abs(dc))) == [1, 2]:
                v |= 4
            if max(abs(dr), abs(dc)) == 1:
                v |= 8
            if d in (-15, -17):
                v |= 16
            if d in (15, 17):
                v |= 32
            lt[d + 119] = v
    out.append('@ ltab: how square a relates to square b, at ltab + 119 + (a - b):')
    out.append('@ 1 same diagonal, 2 same row or column, 4 a knight jump, 8 next to')
    out.append('@ it, 16 a white pawn on b attacks a, 32 a black pawn on b attacks a')
    out.append('ltab:')
    for i in range(0, 239, 16):
        out.append('        .byte ' + ', '.join(str(v) for v in lt[i:i + 16]))
    st = [0] * 239
    for d in range(-119, 120):
        if lt[d + 119] & 3:
            # find the step: the a - b of neighbours in the same direction
            for step in (-17, -16, -15, -1, 1, 15, 16, 17):
                k = d // step if d % step == 0 else 0
                if 1 <= k <= 7 and (lt[step + 119] & lt[d + 119] & 3):
                    st[d + 119] = step
                    break
    out.append('@ stab: for squares a, b on a line, at stab + 119 + (a - b): the step')
    out.append('@ from b towards a')
    out.append('stab:')
    for i in range(0, 239, 16):
        out.append('        .byte ' + ', '.join(str(v) for v in st[i:i + 16]))
    out.append('@ cmask: for each piece code, the ltab bits of the squares it attacks')
    out.append('@ (if nothing is in the way)')
    out.append('cmask:  .byte 0, 16, 4, 1, 2, 3, 0, 0, 0, 32, 4, 1, 2, 3, 0, 0')
    out.append('        .align 2')
    for name, steps, what in (
            ('natt', [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2),
                      (2, -1), (2, 1)], 'a knight'),
            ('katt', [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1),
                      (1, 0), (1, 1)], 'a king')):
        out.append(f'@ {name}: for each square 0..63, the squares {what} there '
                   'attacks, as two words')
        out.append('@ of bits like OCCW (bit n = square n)')
        out.append(f'{name}:')
        for sq in range(64):
            r, c = divmod(sq, 8)
            bits = 0
            for dr, dc in steps:
                if 0 <= r + dr < 8 and 0 <= c + dc < 8:
                    bits |= 1 << ((r + dr) * 8 + c + dc)
            out.append(f'        .word 0x{bits & M32:08X}, 0x{bits >> 32:08X}')
    out += psqt
    with open(OUT, 'w') as f:
        f.write('\n'.join(out) + '\n')


if __name__ == '__main__':
    main()
