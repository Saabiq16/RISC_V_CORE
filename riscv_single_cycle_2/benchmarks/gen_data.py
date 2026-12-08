#!/usr/bin/env python3
# Generates the input data and the golden (expected) results for every kernel.
# Deterministic: fixed seed, so the same data is produced every time.
import random, zlib, sys, os
out = sys.argv[1] if len(sys.argv) > 1 else "."
r = random.Random(20261206)
def w(name, body):
    open(os.path.join(out, f"data_{name}.inc"), "w").write(body)
def words(label, vals):
    return f"{label}:\n" + "".join(f"    .word {v & 0xFFFFFFFF:#010x}\n" for v in vals)

# bubble sort: 16 signed words, includes negatives and duplicates
arr = [r.randint(-50, 100) for _ in range(14)] + [7, 7]; r.shuffle(arr)
w("bubble", '.section .data\n.balign 4\n' + words("arr", arr) + words("exp", sorted(arr)))

# 4x4 integer matrix multiply
A = [[r.randint(0, 9) for _ in range(4)] for _ in range(4)]
Bm = [[r.randint(0, 9) for _ in range(4)] for _ in range(4)]
C = [[sum(A[i][k] * Bm[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
fl = lambda m: [v for row in m for v in row]
w("matmul", '.section .data\n.balign 4\n' + words("matA", fl(A)) + words("matB", fl(Bm)) +
            "matC:\n    .space 64\n" + words("exp", fl(C)))

# FIR: 8 taps, 24 signed input samples, 16 outputs
h = [1, 2, 3, 4, 4, 3, 2, 1]
x = [r.randint(-8, 7) for _ in range(24)]
y = [sum(h[k] * x[n + k] for k in range(8)) for n in range(16)]
w("fir", '.section .data\n.balign 4\n' + words("coef", h) + words("xin", x) +
         "yout:\n    .space 64\n" + words("exp", y))

# CRC32 (reflected, poly 0xEDB88320) over 16 random bytes
msg = bytes(r.randint(0, 255) for _ in range(16))
w("crc", '.section .data\n.balign 4\nmsg:\n    .byte ' + ", ".join(str(b) for b in msg) +
         "\n.balign 4\n" + words("exp_crc", [zlib.crc32(msg)]))
print("data generated in", out)
