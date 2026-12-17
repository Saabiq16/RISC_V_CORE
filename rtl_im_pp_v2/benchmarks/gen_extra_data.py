#!/usr/bin/env python3
import os, random, sys

out = sys.argv[1] if len(sys.argv) > 1 else "."
r = random.Random(20261213)

def u32(x): return x & 0xFFFFFFFF
def s32(x): x &= 0xFFFFFFFF; return x - (1 << 32) if (x >> 31) else x
def s16(x): x &= 0xFFFF; return x - (1 << 16) if (x >> 15) else x

def words(label, vals):
    return f"{label}:\n" + "".join(f"    .word {u32(v):#010x}\n" for v in vals)

# --- 1. mix_dsp_mac golden data ---
vecA = [0x12345678, 0xDCBA9877, 0x7FFF0001, 0xBFFFEDC0,
        0x80000000, 0xFFFFFFFF, 0x00012345, 0xFEDCB987,
        0x5555AAAA, 0xAAAA5555, 0x7FFFFFFF, 0x80000001,
        0x00000000, 0x0000FFFF, 0xFFFF0000, 0x31415926]
vecB = [r.getrandbits(32) for _ in range(16)]
bytesC = [r.randint(0, 255) for _ in range(16)]
halvesD = [r.randint(-32768, 32767) for _ in range(16)]

exp_words, exp_bytes, exp_halves = [], [], []
for i in range(16):
    a = vecA[i]
    b = vecB[(i * 3 + 5) & 15]
    p_lo  = u32(s32(a) * s32(b))
    p_hi  = u32((s32(a) * s32(b)) >> 32)
    p_hsu = u32((s32(a) * u32(b)) >> 32)
    p_hu  = u32((u32(a) * u32(b)) >> 32)
    m = u32((p_lo ^ p_hi) + u32(p_hsu - p_hu))
    acc = 0
    for k in range(4):
        idx = (i + k) & 15
        prod = s32(halvesD[idx] * bytesC[idx])
        acc = u32(acc + u32(prod >> 4))
    val = u32(m ^ acc)
    exp_words.append(val)
    exp_bytes.append(val & 0xFF)
    exp_halves.append(val & 0xFFFF)

with open(os.path.join(out, "data_mix_dsp_mac.inc"), "w") as f:
    f.write(".section .data\n.balign 4\n")
    f.write(words("vecA", vecA))
    f.write(words("vecB", vecB))
    f.write("bytesC:\n    .byte " + ", ".join(str(b) for b in bytesC) + "\n.balign 4\n")
    f.write("halvesD:\n    .half " + ", ".join(str(h & 0xFFFF) for h in halvesD) + "\n.balign 4\n")
    f.write("out_words:\n    .space 64\n")
    f.write("out_bytes:\n    .space 16\n.balign 4\n")
    f.write("out_halves:\n    .space 32\n.balign 4\n")
    f.write(words("exp_words", exp_words))
    f.write("exp_bytes:\n    .byte " + ", ".join(str(b) for b in exp_bytes) + "\n.balign 4\n")
    f.write("exp_halves:\n    .half " + ", ".join(str(h) for h in exp_halves) + "\n.balign 4\n")

# --- 2. mix_feistel_crc_prng golden data ---
K0, K1, K2, K3 = 0x9E3779B9, 0x85EBCA6B, 0xC2B2AE35, 0x27D4EB2F
init_state = [r.getrandbits(32) for _ in range(32)]
st = list(init_state)
audit = []

for rnd in range(16):
    op = rnd & 3
    for idx in range(16):
        L = st[2 * idx]
        R = st[2 * idx + 1]
        if op == 0:
            t2 = u32(s32(R) * s32(K0))
            t3 = u32((u32(R) * K1) >> 32)
            F = u32((t2 ^ t3) + u32(R << 5))
        elif op == 1:
            t2 = u32((s32(R) * s32(K2)) >> 32)
            t3 = u32(s32(R) >> 3)
            F = u32(t2 + t3) ^ (u32(R) >> 7)
        elif op == 2:
            t2 = u32((s32(R) * K3) >> 32)
            t4 = 0xA5A5A5A5 if u32(R) < K0 else 0x5A5A5A5A
            F = u32(t2 - R) ^ t4
        else:
            t2 = u32(s32(R) * s32(R))
            t4 = 0xFFFFFFFF if s32(R) < 0 else 0x13579BDF
            F = u32((t2 ^ t4) + rnd)
        st[2 * idx] = R
        st[2 * idx + 1] = u32(L ^ F)
    # lbu of byte offset rnd*4 = low byte of st[rnd]
    audit.append(st[rnd] & 0xFF)

with open(os.path.join(out, "data_mix_feistel.inc"), "w") as f:
    f.write(".section .data\n.balign 4\n")
    f.write(words("state", init_state))
    f.write("audit_bytes:\n    .space 16\n.balign 4\n")
    f.write(words("exp_state", st))
    f.write("exp_audit:\n    .byte " + ", ".join(str(b) for b in audit) + "\n.balign 4\n")

print("extra benchmark data generated in", out)
