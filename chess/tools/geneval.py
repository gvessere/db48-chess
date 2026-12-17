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
          102, 47, 31, 79, 43, 24, -6, 21,
          12, 37, 59, 57, 58, 101, 84, 22,
          2, 1, 14, 14, 41, 41, 29, 6,
          -21, -9, -12, 20, 16, 11, 1, -17,
          -18, -20, -8, -13, 9, 2, 22, -7,
          -26, -14, -28, -40, -16, 14, 28, -14,
          0, 0, 0, 0, 0, 0, 0, 0],
    'N': [-106, -82, -60, -32, 91, -65, -100, -99,
          12, -20, 20, 17, 2, 43, 4, 16,
          31, 49, 68, 77, 99, 109, 80, 76,
          33, 46, 77, 100, 94, 127, 74, 95,
          0, 24, 57, 62, 74, 67, 59, 20,
          -9, 19, 46, 48, 66, 53, 56, 14,
          -27, -18, 12, 25, 30, 41, 17, 9,
          -57, -8, -23, -16, -6, 11, -4, -42],
    'B': [-19, -35, -56, -111, -58, 25, -39, -33,
          14, 14, 18, -10, 21, -5, 59, 10,
          41, 73, 36, 73, 85, 108, 111, 107,
          18, 9, 68, 61, 74, 75, 22, 34,
          2, 27, 40, 57, 66, 43, 43, 15,
          22, 42, 43, 44, 43, 45, 45, 30,
          41, 51, 61, 23, 32, 47, 65, 42,
          9, 45, 10, 1, -9, -2, 11, 13],
    'R': [-59, -101, -68, -47, 4, 13, -67, -76,
          -39, -50, -46, -14, -17, 18, 15, 17,
          -75, -61, -97, -63, -16, 27, 49, 50,
          -98, -102, -93, -71, -57, -41, -24, -4,
          -128, -105, -111, -86, -81, -68, -15, -34,
          -123, -102, -111, -115, -82, -65, -1, -36,
          -128, -113, -109, -114, -95, -67, -30, -101,
          -91, -102, -101, -87, -73, -69, -71, -62],
    'Q': [-85, -39, 17, 81, 58, 83, 67, -8,
          61, -2, 25, 25, 34, 61, 18, 54,
          26, 48, 39, 68, 46, 112, 127, 159,
          34, 4, 30, 42, 29, 57, 53, 87,
          18, -2, 29, 41, 48, 32, 51, 54,
          16, 28, 29, 25, 25, 37, 54, 62,
          3, 12, 39, 31, 34, 36, 69, 72,
          -16, -17, 2, 30, 7, -14, 9, -2],
    'K': [194, 59, 110, -6, -95, 71, 36, -25,
          44, 22, 29, 63, 11, 108, 16, 32,
          63, -60, 2, -152, 18, 46, 47, -36,
          -87, -34, -104, -219, -153, -127, -117, -190,
          -104, -90, -126, -116, -175, -138, -117, -120,
          -59, 0, -60, -113, -94, -83, -21, -49,
          51, 22, 14, -62, -56, -11, 49, 58,
          -20, 91, 66, -40, 29, -25, 89, 79],
}

# End game square bonuses, tuned the same way.
EG = {
    'P': [0, 0, 0, 0, 0, 0, 0, 0,
          212, 234, 220, 153, 185, 213, 257, 226,
          44, 33, 1, -36, -31, 0, 13, 20,
          12, 24, -5, -22, -24, -10, 12, 3,
          2, 8, -13, -20, -18, -10, 0, -11,
          -5, 8, -15, -10, -10, -7, -2, -12,
          5, 6, 5, -17, 7, -1, -1, -15,
          0, 0, 0, 0, 0, 0, 0, 0],
    'N': [-69, 7, 23, 4, -41, 13, -6, -71,
          -14, 40, 32, 38, 44, 24, 18, -13,
          4, 33, 46, 45, 36, 27, 33, -2,
          25, 53, 62, 67, 54, 56, 73, 28,
          26, 32, 49, 68, 66, 51, 38, 24,
          18, 39, 37, 55, 47, 33, 30, 11,
          9, 36, 35, 30, 24, 19, 14, 6,
          13, -39, 18, 23, 15, 11, -29, -11],
    'B': [29, 14, 22, 51, 18, 20, 26, 11,
          -3, 32, 28, 28, 5, 31, 19, 4,
          19, 19, 40, 19, 19, 47, 23, 24,
          26, 59, 30, 48, 51, 30, 52, 27,
          17, 37, 52, 57, 40, 37, 33, 4,
          28, 33, 52, 57, 46, 40, 20, 20,
          11, 9, 18, 27, 31, 14, 13, -18,
          17, 6, -15, 29, 23, 8, 9, 0],
    'R': [59, 79, 58, 49, 44, 42, 70, 74,
          71, 79, 81, 61, 54, 45, 34, 50,
          60, 64, 61, 56, 28, 30, 23, 15,
          64, 72, 65, 58, 45, 43, 39, 21,
          71, 54, 65, 53, 55, 43, 18, 24,
          45, 39, 57, 56, 40, 38, 10, 21,
          49, 52, 56, 57, 47, 36, 16, 38,
          59, 61, 70, 62, 52, 60, 59, 30],
    'Q': [104, 67, 41, 9, 65, 6, 23, 26,
          45, 82, 84, 112, 128, 139, 92, 54,
          35, 64, 100, 102, 90, 146, 106, 94,
          9, 112, 94, 98, 185, 146, 146, 105,
          52, 119, 85, 131, 116, 128, 124, 91,
          19, 43, 112, 101, 102, 121, 101, 42,
          7, 76, 35, 52, 66, 60, 11, -14,
          67, 51, 39, 11, 62, 88, 16, 26],
    'K': [51, 51, -12, -18, -3, 33, -5, -29,
          -6, 57, 24, 8, 47, 37, 45, 11,
          -18, 32, 20, 56, 22, 50, 48, 18,
          -7, 26, 35, 58, 36, 41, 40, 15,
          -20, 10, 20, 29, 38, 35, 12, -14,
          -28, -11, 18, 27, 19, 11, -13, -26,
          -37, -25, -15, 9, 6, -12, -34, -61,
          -140, -77, -67, -42, -77, -42, -83, -108],
}

# Pawn structure and rooks (pterms in engine.s), middle game, end game:
# passed pawns by rank from their own side (index 1 = 2nd rank .. 6 =
# 7th), a pawn being passed when no enemy pawn stands ahead of it on its
# file or the next ones; each pawn beyond the first on a file; rooks on a
# file with no pawn, and on one with only enemy pawns. Tuned with the
# tables.
PASSED_MG = [0, -30, -38, -24, 7, 4, -31, 0]
PASSED_EG = [0, 1, 14, 35, 68, 143, 145, 0]
DOUBLED = (-25, -39)
ROOK_OPEN = (72, 22)
ROOK_HALF = (38, 35)
BISHOP_PAIR = (35, 51)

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
    out.append('@ pterm: the pawn structure and rook terms (see PASSED_MG ...), mg * 65536')
    out.append('@ + eg: passed pawns by rank (8 words), doubled, rook on an open file,')
    out.append('@ rook on a half-open file, bishop pair')
    words = [(PASSED_MG[i] * 65536 + PASSED_EG[i]) & M32 for i in range(8)]
    for mg, eg in (DOUBLED, ROOK_OPEN, ROOK_HALF, BISHOP_PAIR):
        words.append((mg * 65536 + eg) & M32)
    out.append('pterm:')
    for i in range(0, len(words), 8):
        out.append('        .word ' + ', '.join(f'0x{w:08X}' for w in words[i:i + 8]))
    out += psqt
    with open(OUT, 'w') as f:
        f.write('\n'.join(out) + '\n')


if __name__ == '__main__':
    main()
