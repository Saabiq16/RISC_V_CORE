#!/usr/bin/env python3
# Independent RV32I instruction-set emulator: cross-checks the RTL's dynamic counts.
import sys, re
def load(hexfile):
    mem = {}; addr = 0
    for tok in open(hexfile).read().split():
        if tok.startswith('@'): addr = int(tok[1:], 16) * 4
        else: mem[addr] = int(tok, 16); addr += 4
    return mem
def sx(v, b): return v - (1 << b) if v & (1 << (b - 1)) else v
def run(hexfile):
    m = load(hexfile); R = [0]*32; pc = 0
    c = dict(instr=0, loads=0, stores=0, branches=0, taken=0, jumps=0, load_use=0)
    prev_load = False; prev_rd = 0
    def rd32(a): return m.get(a & ~3, 0)
    def rdb(a): return (rd32(a) >> (8*(a & 3))) & 0xFF
    def wr(a, v, n):
        w = m.get(a & ~3, 0); sh = 8*(a & 3); mask = ((1 << (8*n)) - 1) << sh
        m[a & ~3] = (w & ~mask) | ((v << sh) & mask)
    while True:
        i = m[pc]; op = i & 0x7F; rd = (i >> 7) & 31; f3 = (i >> 12) & 7; rs1 = (i >> 15) & 31; rs2 = (i >> 20) & 31; f7 = i >> 25
        c['instr'] += 1
        u1 = op in (0x33, 0x13, 0x03, 0x23, 0x63, 0x67); u2 = op in (0x33, 0x23, 0x63)
        if prev_load and prev_rd and ((u1 and rs1 == prev_rd) or (u2 and rs2 == prev_rd)): c['load_use'] += 1
        a, b = R[rs1], R[rs2]; npc = pc + 4; res = None
        immI = sx(i >> 20, 12); immS = sx(((i >> 25) << 5) | ((i >> 7) & 31), 12)
        immB = sx(((i >> 31) << 12) | (((i >> 7) & 1) << 11) | (((i >> 25) & 63) << 5) | (((i >> 8) & 15) << 1), 13)
        immJ = sx(((i >> 31) << 20) | (((i >> 12) & 255) << 12) | (((i >> 20) & 1) << 11) | (((i >> 21) & 1023) << 1), 21)
        isload = False
        if op == 0x33 or op == 0x13:
            bb = b if op == 0x33 else immI & 0xFFFFFFFF
            sub = (op == 0x33 and f7 == 0x20); sra = f7 == 0x20 if (op == 0x33 or f3 == 5) else False
            if f3 == 0: res = a - bb if sub else a + bb
            elif f3 == 1: res = a << (bb & 31)
            elif f3 == 2: res = int(sx(a, 32) < sx(bb & 0xFFFFFFFF, 32))
            elif f3 == 3: res = int(a < (bb & 0xFFFFFFFF))
            elif f3 == 4: res = a ^ bb
            elif f3 == 5: res = (sx(a, 32) >> (bb & 31)) if sra else (a >> (bb & 31))
            elif f3 == 6: res = a | bb
            else: res = a & bb
        elif op == 0x37: res = i & 0xFFFFF000
        elif op == 0x17: res = pc + (i & 0xFFFFF000)
        elif op == 0x03:
            ad = (a + immI) & 0xFFFFFFFF; c['loads'] += 1; isload = True
            if f3 == 0: res = sx(rdb(ad), 8)
            elif f3 == 4: res = rdb(ad)
            elif f3 == 1: res = sx(rdb(ad) | rdb(ad+1) << 8, 16)
            elif f3 == 5: res = rdb(ad) | rdb(ad+1) << 8
            else: res = rd32(ad)
        elif op == 0x23:
            ad = (a + immS) & 0xFFFFFFFF; c['stores'] += 1
            if ad == 0x20000000:
                return ("PASS" if b == 123456789 else "FAIL"), c
            wr(ad, b, {0: 1, 1: 2, 2: 4}[f3])
        elif op == 0x63:
            c['branches'] += 1
            sa, sb = sx(a, 32), sx(b, 32)
            t = [a == b, a != b, None, None, sa < sb, sa >= sb, a < b, a >= b][f3]
            if t: c['taken'] += 1; npc = pc + immB
        elif op == 0x6F: res = pc + 4; npc = pc + immJ; c['jumps'] += 1
        elif op == 0x67: res = pc + 4; npc = (a + immI) & ~1; c['jumps'] += 1
        else: raise SystemExit(f"unsupported opcode {op:#x} at {pc:#x}")
        if res is not None and rd: R[rd] = res & 0xFFFFFFFF
        prev_load = isload; prev_rd = rd; pc = npc & 0xFFFFFFFF
if __name__ == "__main__":
    st, c = run(sys.argv[1]); print(st, " ".join(f"{k}={v}" for k, v in c.items()))
