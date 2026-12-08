#!/bin/bash
# usage: build.sh <src.s> <out.hex>   (rv32i, linked at 0)
set -e
T=riscv64-unknown-elf
$T-as -march=rv32i -mabi=ilp32 "$1" -o "${2%.hex}.o"
$T-ld -m elf32lriscv -Ttext=0x0 "${2%.hex}.o" -o "${2%.hex}.elf"
$T-objcopy -O verilog --verilog-data-width=4 "${2%.hex}.elf" "$2"
