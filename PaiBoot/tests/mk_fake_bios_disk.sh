#!/usr/bin/env bash
# Creates an MBR disk with one NTFS-looking partition whose boot sector prints a message.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$1; T=build/fakebios; mkdir -p $T
cat > $T/vbr.S <<'ASM'
.code16
.section .text
.global _start
_start:
  jmp start
  nop
  .ascii "NTFS    "
start:
  cli
  xorw %ax, %ax
  movw %ax, %ds
  sti
  movw $msg, %si
1: lodsb
  testb %al, %al
  jz 2f
  movb $0x0E, %ah
  int $0x10
  jmp 1b
2: hlt
  jmp 2b
msg: .asciz "FAKE WINDOWS BOOTED (chainload ok)"
.org 510
.word 0xAA55
ASM
as --32 $T/vbr.S -o $T/vbr.o && ld -m elf_i386 -Ttext=0x7C00 --oformat binary -o $T/vbr.bin $T/vbr.o
truncate -s 32M "$OUT"
python3 - "$OUT" <<'PY'
import struct, sys
img = sys.argv[1]
mbr = bytearray(512)
mbr[446:462] = struct.pack("<B3sB3sII", 0x80, b"\x00\x00\x00", 0x07, b"\x00\x00\x00", 2048, 40000)
mbr[510:512] = b"\x55\xAA"
with open(img, "r+b") as f:
    f.write(mbr)
    f.seek(2048 * 512); f.write(open("build/fakebios/vbr.bin", "rb").read())
PY
