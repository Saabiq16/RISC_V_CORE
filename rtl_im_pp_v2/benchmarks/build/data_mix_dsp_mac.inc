.section .data
.balign 4
vecA:
    .word 0x12345678
    .word 0xdcba9877
    .word 0x7fff0001
    .word 0xbfffedc0
    .word 0x80000000
    .word 0xffffffff
    .word 0x00012345
    .word 0xfedcb987
    .word 0x5555aaaa
    .word 0xaaaa5555
    .word 0x7fffffff
    .word 0x80000001
    .word 0x00000000
    .word 0x0000ffff
    .word 0xffff0000
    .word 0x31415926
vecB:
    .word 0x48a2bd73
    .word 0x5ac3efe3
    .word 0x4939c2d2
    .word 0xe0e5f695
    .word 0x866039c9
    .word 0xe1c96209
    .word 0x784fc64f
    .word 0x97a28bc3
    .word 0xc7e1c534
    .word 0x76895e9a
    .word 0xdf4d8ce9
    .word 0xe1215aba
    .word 0x97ec3466
    .word 0xdbfcf84c
    .word 0x1ea408b5
    .word 0x054635f0
bytesC:
    .byte 176, 107, 162, 58, 25, 4, 29, 52, 107, 179, 18, 139, 34, 67, 5, 213
.balign 4
halvesD:
    .half 42013, 11860, 47543, 62740, 48530, 34735, 57787, 22063, 60166, 47820, 35147, 40906, 18438, 4367, 11752, 1198
.balign 4
out_words:
    .space 64
out_bytes:
    .space 16
.balign 4
out_halves:
    .space 32
.balign 4
exp_words:
    .word 0x0b0b5274
    .word 0xde74d050
    .word 0x890b1c62
    .word 0xa86cc107
    .word 0xf7da4372
    .word 0xf33fbab3
    .word 0xa3ac9372
    .word 0xcc7e0f13
    .word 0xcc1d0f35
    .word 0x941cc86d
    .word 0x9095e539
    .word 0x3cb5beb4
    .word 0x00012d1e
    .word 0x9c7afd27
    .word 0xcf544b7d
    .word 0x6d73ebe0
exp_bytes:
    .byte 116, 80, 98, 7, 114, 179, 114, 19, 53, 109, 57, 180, 30, 39, 125, 224
.balign 4
exp_halves:
    .half 21108, 53328, 7266, 49415, 17266, 47795, 37746, 3859, 3893, 51309, 58681, 48820, 11550, 64807, 19325, 60384
.balign 4
