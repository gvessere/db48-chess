#!/usr/bin/env python3
# Run Chess (built by tools/build.py) in Unicorn with a fake DMCP:
# screen buffer, line/full refresh, key queue, clock. Records what the LCD
# shows (only what was sent with write_line / forced refresh).
import struct, subprocess, re, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
from unicorn import *
from unicorn.arm_const import *
from PIL import Image

# CALC_MODEL=dm42 runs the program as on the original DM42: a Cortex-M4 in
# CPUID, with DMCP and its system data (SDB) at the DM42's addresses. The
# default is the DM42n (Cortex-M33), whose addresses the DM32 shares.
MODEL = os.environ.get('CALC_MODEL', os.environ.get('CHESS_MODEL', 'dm42n'))
CPUID = 0x410FC241 if MODEL == 'dm42' else 0x411FD210
BASE = os.path.join(ROOT, 'build', 'chess')
BIN = BASE + '.bin'
DMCP = 0x08000201 if MODEL == 'dm42' else 0x08000301
SDB = 0x10002000 if MODEL == 'dm42' else 0x20000000
FUNCS = {24: 'LCD_POWER_ON', 28: 'LCD_POWER_OFF', 228: 'RTC_WAKEUP_DELAY', 500: 'SYS_TIMER_DISABLE',
         528: 'SYS_CRITICAL_START', 532: 'SYS_CRITICAL_END', 536: 'SYS_SLEEP', 648: 'LCD_REFRESH_WAIT',
         32: 'LCD_WRITE_LINE', 40: 'LINE_ADDR', 44: 'CLEAR_BUF', 52: 'FORCED_REFRESH',
         204: 'RTC_READ', 380: 'KEY_EMPTY', 392: 'KEY_POP', 516: 'SYS_DELAY', 524: 'CURRENT_MS', 592: 'READ_KEY'}
CODE, FB, STACK_TOP = 0x20100000, 0x20180000, 0x20080000
STUB0 = DMCP - 1

def build():
    subprocess.check_call([sys.executable, os.path.join(ROOT, 'tools', 'build.py')],
                          stdout=subprocess.DEVNULL)
    return open(BIN, 'rb').read()

def symbols():
    out = subprocess.check_output(['arm-none-eabi-nm', BASE + '.o']).decode()
    return {l.split()[2]: int(l.split()[0], 16) for l in out.splitlines() if len(l.split()) == 3}

API = ['Version','Depth','PushInteger','PopInteger','PushUnsigned','PushReal','PopReal','PushFloat','PopFloat','PushText','PopText','Evaluate','Error','Interrupted',
       'ReadFile','WriteFile','Assemble','SelectFile','SelectNewFile','ReadFileAt','NewData','DataBytes','ResizeData']
API_VERSION = 5
TABLE, ASTUB = 0x30001000, 0x30000000
DATA_HEAP, DATA_SIZE = 0x31000000, 0x1000000   # Bytes of data objects

def plain_sto(src):
    """The command that stores X where it was found, among the enclosing
    directories, as a plain STO: there are no directories here (tried on
    the real DB48x)."""
    m = re.search(r"PATH SWAP IFERR '(\w+)' RCL ", src)
    if not m:
        return src
    x = m.group(1)
    cmd = (f"PATH SWAP IFERR '{x}' RCL THEN DROP ELSE DROP WHILE IFERR PATH {{ {x} }} + RCL "
           f"THEN DROP PATH SIZE 1 > ELSE DROP 0 END REPEAT UPDIR END END IFERR '{x}' STO THEN DROP "
           "SWAP END WHILE DUP SIZE REPEAT DUP 1 GET EVAL TAIL END DROP")
    assert cmd in src, src
    return src.replace(cmd, f"'{x}' STO")


class Data:
    """A data object: its bytes live in the emulated memory, at addr."""
    def __init__(self, addr, length, game=None):
        self.addr, self.length, self.game = addr, length, game

    def __repr__(self):
        return f'Data({self.length} bytes)'


# ChessData, the one variable Chess keeps (see save.s), and the three
# variables older versions kept, which the tests still use to describe a
# state: ChessGame (the game text), ChessPlayers (a list of names) and
# ChessGames (a list of records, each [date, white, black, result, moves])
LEGACY = ('ChessGame', 'ChessPlayers', 'ChessGames')


def encode_chessdata(game=None, players=(), records=()):
    g = (game or '').encode()
    b = b'CHD1' + struct.pack('<H', len(g)) + g + bytes([len(players)])
    for p in players:
        b += bytes([len(p.encode())]) + p.encode()
    for r in records:
        body = b''.join(bytes([len(f.encode())]) + f.encode() for f in r[:4])
        body += struct.pack('<H', len(r[4].encode())) + r[4].encode()
        b += struct.pack('<H', len(body)) + body
    return b


def decode_chessdata(b):
    """-> (game text or None, players, records)"""
    assert b[:4] == b'CHD1', b[:8]
    n = struct.unpack('<H', b[4:6])[0]
    game = b[6:6 + n].decode() if n else None
    i = 6 + n
    players = []
    for _ in range(b[i]):
        l = b[i + 1]; players.append(b[i + 2:i + 2 + l].decode()); i += 1 + l
    i += 1
    records = []
    while i < len(b):
        n = struct.unpack('<H', b[i:i + 2])[0]
        body, i = b[i + 2:i + 2 + n], i + 2 + n
        assert len(body) == n, 'record past the end'
        r, k = [], 0
        for _ in range(4):
            l = body[k]; r.append(body[k + 1:k + 1 + l].decode()); k += 1 + l
        l = struct.unpack('<H', body[k:k + 2])[0]
        r.append(body[k + 2:k + 2 + l].decode())
        assert k + 2 + l == n, 'bad record'
        records.append(r)
    return game, players, records


class RVars(dict):
    """The RPL variables. ChessGame, ChessPlayers and ChessGames read as
    their part of ChessData"""
    def __init__(self, game, d):
        # Data objects of another run (rvars=g.rvars) are copied into
        # this one's memory
        d = {k: (game.new_data(v.game.data(v)) if isinstance(v, Data)
                 and v.game is not game else v)
             for k, v in dict.items(d)}
        super().__init__(d)
        self.game = game
        if any(dict.__contains__(self, k) for k in LEGACY):
            data = encode_chessdata(self.pop('ChessGame', None),
                                    self.pop('ChessPlayers', []),
                                    self.pop('ChessGames', []))
            dict.__setitem__(self, 'ChessData', game.new_data(data))

    def parts(self):
        d = dict.get(self, 'ChessData')
        if not isinstance(d, Data):
            return None, [], []
        return decode_chessdata(self.game.data(d))

    def __getitem__(self, k):
        if k in LEGACY:
            v = self.parts()[LEGACY.index(k)]
            if not v:
                raise KeyError(k)
            return v
        return dict.__getitem__(self, k)

    def __contains__(self, k):
        if k in LEGACY:
            return bool(self.parts()[LEGACY.index(k)])
        return dict.__contains__(self, k)

    def get(self, k, default=None):
        return self[k] if k in self else default

class RplError(Exception):
    pass

class Game:
    def __init__(self, code=None, ms_step=7, rvars=None):
        self.code = code or build()
        self.mu = mu = Uc(UC_ARCH_ARM, UC_MODE_THUMB | UC_MODE_MCLASS)
        mu.mem_map(0x08000000, 0x10000)
        mu.mem_map(0x20000000, 0x200000)
        if SDB < 0x20000000:
            mu.mem_map(SDB & ~0xFFFF, 0x10000)
        mu.mem_map(0xE000E000, 0x1000)          # CPUID tells the model
        mu.mem_write(0xE000ED00, struct.pack('<I', CPUID))
        mu.mem_write(CODE, self.code)
        for off in FUNCS:
            mu.mem_write(STUB0 + off, b'\x70\x47')
        mu.hook_add(UC_HOOK_CODE, self.hook, begin=STUB0, end=STUB0 + 700)
        self.lcd_on = True
        self.sleeps = 0
        self.shown = bytearray(b'\xff' * (52 * 240))
        self.keys = []
        self.clock = 1000
        self.ms_step = ms_step
        self.frames = []
        self.dirty = False
        self.idle = False
        self.wake = False
        self.calls = {}
        mu.mem_write(FB, b'\xff' * (52 * 241))
        mu.mem_map(0x30000000, 0x10000)
        for i in range(len(API)):
            mu.mem_write(ASTUB + 4*i, b'\x70\x47\x00\xbf')
            mu.mem_write(TABLE + 4*i, struct.pack('<I', (ASTUB + 4*i) | 1))
        mu.mem_write(TABLE, struct.pack('<I', API_VERSION))
        mu.mem_map(DATA_HEAP, DATA_SIZE)
        self.heap = DATA_HEAP
        self.error = None
        mu.hook_add(UC_HOOK_CODE, self.api, begin=ASTUB, end=ASTUB + 4*len(API) - 1)
        self.rpl = []
        self.rvars = RVars(self, {} if rvars is None else rvars)
        self.rlog = []
        self.rerrors = []
        self.now = (2026, 12, 4, 13, 56)
        self.free = 70000       # what FreeMemory answers
        self.scratch = []       # scratch areas pushed (data objects)
        self.redraws = 0        # 0 FREEZE evaluated

    def api(self, mu, addr, size, ud):
        name = API[(addr - ASTUB) // 4]
        r0, r1 = mu.reg_read(UC_ARM_REG_R0), mu.reg_read(UC_ARM_REG_R1)
        lr = mu.reg_read(UC_ARM_REG_LR)
        where = 'from code' if CODE <= lr < CODE + len(self.code) else 'tail call'
        res = 0
        if name == 'Depth':
            res = len(self.rpl)
        elif name == 'PushText':
            self.rpl.append(bytes(mu.mem_read(r0, r1)).decode())
        elif name == 'PopText':
            v = self.rpl.pop()
            cap = struct.unpack('<I', mu.mem_read(r1, 4))[0]
            assert isinstance(v, str), v
            b = v.encode()
            mu.mem_write(r0, b[:cap]); mu.mem_write(r1, struct.pack('<I', len(b)))
        elif name == 'NewData':
            if r0 > 4096:       # A scratch area (with_scratch)
                assert r0 + 4 <= self.free, (r0, self.free)
            obj = self.new_data(bytes(r0))
            if r0 > 4096:
                self.scratch.append(obj)
            self.rpl.append(obj)
        elif name == 'DataBytes':
            obj = self.rpl[-r0] if 0 < r0 <= len(self.rpl) else None
            if isinstance(obj, Data):
                mu.mem_write(r1, struct.pack('<I', obj.addr))
                mu.mem_write(mu.reg_read(UC_ARM_REG_R2), struct.pack('<I', obj.length))
            else:
                res = 1
        elif name == 'ResizeData':
            obj = self.rpl[-r0] if 0 < r0 <= len(self.rpl) else None
            if isinstance(obj, Data):
                b = (self.data(obj) + bytes(r1))[:r1]
                self.rpl[-r0] = self.new_data(b)
            else:
                res = 1
        elif name == 'Error':
            self.error = bytes(mu.mem_read(r0, 200)).split(b'\0')[0].decode()
        elif name == 'PopInteger':
            v = self.rpl.pop(); assert isinstance(v, int), v
            mu.mem_write(r0, struct.pack('<i', v))
        elif name == 'PushInteger':
            self.rpl.append(struct.unpack('<i', struct.pack('<I', r0))[0])
        elif name == 'Evaluate':
            src = plain_sto(bytes(mu.mem_read(r0, r1)).decode())
            self.rlog.append((src, where))
            try:
                self.rpl_eval(src.replace('Data ""', 'Data""').split())
            except RplError as e:
                self.rerrors.append((src, str(e)))
                res = 1
        else:
            raise RuntimeError('unexpected API ' + name)
        mu.reg_write(UC_ARM_REG_R0, res)

    def hook(self, mu, addr, size, ud):
        name = FUNCS[addr - STUB0]
        self.calls[name] = self.calls.get(name, 0) + 1
        r0 = mu.reg_read(UC_ARM_REG_R0)
        res = 0
        if name == 'LINE_ADDR':
            res = FB + 2 + 52 * r0
        elif name == 'LCD_WRITE_LINE':
            hdr = bytes(mu.mem_read(r0, 2))
            y = 240 - hdr[1]
            assert hdr[0] == 1 and 0 <= y < 240, hdr
            self.shown[52 * y:52 * y + 52] = mu.mem_read(r0, 52)
            self.dirty = True
        elif name == 'FORCED_REFRESH':
            self.shown[:] = mu.mem_read(FB, 52 * 240)
            self.dirty = True
            self.snap()
        elif name == 'CLEAR_BUF':
            mu.mem_write(FB, b'\xff' * (52 * 240))
        elif name == 'KEY_EMPTY':
            res = 0 if self.keys else 1
        elif name == 'KEY_POP':
            res = self.keys.pop(0) if self.keys else 0
        elif name == 'SYS_SLEEP':
            self.sleeps += 1
            if self.wake:              # Woken by whatever run() brought
                self.wake = False
            elif not self.keys:          # Sleeping until a key we don't have
                self.idle = True
                mu.emu_stop()
        elif name == 'LCD_POWER_OFF':
            self.lcd_on = False
        elif name == 'LCD_POWER_ON':
            self.lcd_on = True
        elif name in ('RTC_WAKEUP_DELAY', 'SYS_TIMER_DISABLE', 'SYS_CRITICAL_START', 'SYS_CRITICAL_END', 'LCD_REFRESH_WAIT'):
            pass
        elif name == 'SYS_DELAY':
            self.clock += r0
            if self.wake:              # Resumed here: the delay is over
                self.wake = False
            elif not self.keys:        # Waiting for a key we don't have
                self.idle = True
                mu.emu_stop()
        elif name == 'RTC_READ':       # tm_t at r0, dt_t at r1
            y, mo, d, h, mi = self.now
            r1 = mu.reg_read(UC_ARM_REG_R1)
            mu.mem_write(r0, bytes([h, mi, 0, 0, 0]))
            mu.mem_write(r1, struct.pack('<HBB', y, mo, d))
        elif name == 'CURRENT_MS':
            if self.dirty:
                self.snap()
            self.clock += self.ms_step
            res = self.clock
        mu.reg_write(UC_ARM_REG_R0, res & 0xFFFFFFFF)

    # Tiny RPL, enough for what the game evaluates: names, integers, lists
    # (Python lists), texts (str); RCL STO PURGE SWAP DUP OVER DROP + ==
    # ToList Get Explode Size ROLL; IF THEN ELSE END and IFERR THEN END, nested.
    # A failing command puts its arguments back (as DB48x does), then the
    # error goes to the nearest IFERR, or out of Evaluate.
    def rpl_eval(self, toks):
        i = 0
        while i < len(toks):
            t = toks[i]
            if t in ('IF', 'IFERR'):
                th, el, en = self.rpl_match(toks, i)
                if t == 'IFERR':
                    try:
                        self.rpl_eval(toks[i + 1:th])
                    except RplError:
                        self.rpl_eval(toks[th + 1:en])
                else:
                    self.rpl_eval(toks[i + 1:th])
                    c = self.rpl.pop()
                    if c:
                        self.rpl_eval(toks[th + 1:el if el else en])
                    elif el:
                        self.rpl_eval(toks[el + 1:en])
                i = en + 1
                continue
            snap = list(self.rpl)
            try:
                self.rpl_cmd(t)
            except (IndexError, KeyError, TypeError, AssertionError, ValueError) as e:
                self.rpl = snap
                raise RplError(f'{t}: {e!r}')
            i += 1

    def rpl_match(self, toks, i):
        depth, th, el = 0, None, None
        for k in range(i + 1, len(toks)):
            if toks[k] in ('IF', 'IFERR'): depth += 1
            elif toks[k] == 'END':
                if depth == 0: return th, el, k
                depth -= 1
            elif depth == 0 and toks[k] == 'THEN' and th is None: th = k
            elif depth == 0 and toks[k] == 'ELSE': el = k
        raise RplError('unmatched ' + toks[i])

    def rpl_cmd(self, t):
        st = self.rpl
        if t.startswith("'"): st.append(('name', t.strip("'")))
        elif t.lstrip('-').isdigit(): st.append(int(t))
        elif t == 'RCL':
            n = st.pop()[1]; st.append(self.rvars[n])
        elif t == 'STO':
            n = st.pop()[1]; self.rvars[n] = st.pop()
        elif t == 'PURGE':
            n = st.pop()[1]; del self.rvars[n]
        elif t == 'SWAP': st[-1], st[-2] = st[-2], st[-1]
        elif t == 'DUP': st.append(st[-1])
        elif t == 'OVER': st.append(st[-2])
        elif t == 'DROP': st.pop()
        elif t == '+':
            y = st.pop(); x = st.pop()
            if not ((isinstance(x, str) and isinstance(y, str)) or
                    (isinstance(x, list) and isinstance(y, list))):
                raise TypeError('bad + arguments')
            st.append(x + y)
        elif t == '==':
            y = st.pop(); x = st.pop()
            st.append(1 if type(x) == type(y) and x == y else 0)
        elif t == 'ToList':
            n = st.pop(); assert isinstance(n, int) and 0 <= n <= len(st)
            items = st[len(st) - n:]; del st[len(st) - n:]; st.append(items)
        elif t == 'Get':
            i = st.pop(); l = st.pop(); assert isinstance(l, list) and 1 <= i <= len(l)
            st.append(l[i - 1])
        elif t == 'Explode':
            l = st.pop(); assert isinstance(l, list)
            st.extend(l); st.append(len(l))
        elif t == 'ROLL':
            n = st.pop(); assert isinstance(n, int) and 1 <= n <= len(st)
            st.append(st.pop(-n))
        elif t == 'FREEZE':     # 0 FREEZE: DB48x redraws its screen
            assert st.pop() == 0
            self.redraws += 1
        elif t == 'Data""':
            st.append(self.new_data(b''))
        elif t == 'FreeMemory':
            st.append(self.free)
        elif t == 'Size':
            x = st.pop(); assert isinstance(x, (list, str)); st.append(len(x))
        else: raise RplError('rpl: unknown ' + t)

    def new_data(self, contents):
        """A data object holding the given bytes, in the emulated memory.
        The heap only grows: an address is never given twice."""
        obj = Data(self.heap, len(contents), self)
        assert self.heap + len(contents) <= DATA_HEAP + DATA_SIZE, 'data heap full'
        self.mu.mem_write(self.heap, bytes(contents))
        self.heap += (len(contents) + 8 + 7) & ~7
        return obj

    def data(self, obj):
        """The bytes of a data object."""
        return bytes(self.mu.mem_read(obj.addr, obj.length))

    def snap(self):
        self.frames.append(self.image())
        self.dirty = False

    def image(self, data=None):
        data = self.shown if data is None else data
        im = Image.new('L', (400, 240), 255)
        px = im.load()
        for y in range(240):
            line = data[52 * y + 2:52 * y + 52]
            for x in range(400):
                b = 399 - x
                if not (line[b >> 3] >> (b & 7)) & 1:
                    px[x, y] = 0
        return im

    def start(self):
        mu = self.mu
        mu.reg_write(UC_ARM_REG_SP, STACK_TOP)
        for r, v in ((UC_ARM_REG_R4, 0x44), (UC_ARM_REG_R11, 0xBB)):
            mu.reg_write(r, v)
        mu.reg_write(UC_ARM_REG_R0, TABLE)
        mu.reg_write(UC_ARM_REG_R9, TABLE)
        self.ret = 0x20000100
        mu.mem_write(self.ret, b'\x00\xbf\x00\xbf')
        mu.reg_write(UC_ARM_REG_LR, self.ret | 1)
        self.pc = CODE | 1
        self.done = False
        self.minsp = STACK_TOP
        return self.run([])

    def run(self, keys):
        self.keys += keys
        self.idle = False
        self.wake = True
        self.mu.emu_start(self.pc, self.ret)
        pc = self.mu.reg_read(UC_ARM_REG_PC)
        if pc == self.ret:
            self.done = True
        else:
            self.pc = pc | 1
            # resume inside SYS_DELAY stub: it will return normally
        return self

    def calc_state(self, set_bits=0, clear_bits=0):
        v = struct.unpack('<I', self.mu.mem_read(SDB, 4))[0]
        v = (v | set_bits) & ~clear_bits
        self.mu.mem_write(SDB, struct.pack('<I', v))
        return v

    def save(self, path, scale=2):
        self.image().resize((400 * scale, 240 * scale), Image.NEAREST).save(path)

K = dict(ENTER=13, BSP=17, UP=18, K8=20, DOWN=23, K4=24, K5=25, K6=26, K1=29, K2=30, K3=31,
         SUB=32, EXIT=33, ADD=37, F1=38, F2=39, F3=40, F4=41, F5=42, K7=19, K9=21)
