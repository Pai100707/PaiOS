#!/usr/bin/env python3
"""Wrap a linked PIE ELF (image base 0x1000) into a PE32+ EFI application. Usage: elf2pe.py in.elf out.efi machine"""
import struct, sys

elf, out, machine = sys.argv[1], sys.argv[2], int(sys.argv[3], 0)
d = open(elf, "rb").read()
assert d[:4] == b"\x7fELF" and d[4] == 2, "need ELF64"
entry = struct.unpack_from("<Q", d, 24)[0]
phoff, = struct.unpack_from("<Q", d, 32)
phsz, phnum = struct.unpack_from("<HH", d, 54)
BASE = 0x1000
loads = []
for i in range(phnum):
    t, fl, off, va, pa, fsz, msz, al = struct.unpack_from("<IIQQQQQQ", d, phoff + i * phsz)
    if t == 1:
        loads.append((va, off, fsz, msz))
assert loads and min(l[0] for l in loads) == BASE, "image base must be 0x1000"
end = max(va + msz for va, off, fsz, msz in loads)
mem = bytearray(end - BASE)
for va, off, fsz, msz in loads:
    mem[va - BASE:va - BASE + fsz] = d[off:off + fsz]
# only RELATIVE relocations are supported (checked by readelf in the build script)
vsize = (len(mem) + 0xFFF) & ~0xFFF
raw = bytes(mem).rstrip(b"\0") or b"\0"
rawsize = (len(raw) + 0xFFF) & ~0xFFF
hdr = bytearray(0x1000)
hdr[0:2] = b"MZ"; struct.pack_into("<I", hdr, 0x3C, 0x40)
p = 0x40
hdr[p:p + 4] = b"PE\0\0"
struct.pack_into("<HHIIIHH", hdr, p + 4, machine, 1, 0, 0, 0, 240, 0x0206)
o = p + 24
struct.pack_into("<HBBIIIII", hdr, o, 0x20B, 0, 0, rawsize, 0, 0, entry - 0, BASE)
struct.pack_into("<Q", hdr, o + 24, 0)                       # ImageBase
struct.pack_into("<IIHHHHHHIIIIHH", hdr, o + 32, 0x1000, 0x1000, 0, 0, 0, 0, 0, 0, 0,
                 0x1000 + vsize, 0x1000, 0, 10, 0)           # sections align, file align, ..., SizeOfImage, SizeOfHeaders, checksum, Subsystem
struct.pack_into("<QQQQI", hdr, o + 72, 0x10000, 0x1000, 0x100000, 0x1000, 0)
struct.pack_into("<I", hdr, o + 108, 16)                     # NumberOfRvaAndSizes
s = o + 112 + 16 * 8
hdr[s:s + 8] = b".text\0\0\0"
struct.pack_into("<IIIIIIHHI", hdr, s + 8, vsize, 0x1000, rawsize, 0x1000, 0, 0, 0, 0, 0xE0000020)
open(out, "wb").write(bytes(hdr) + raw.ljust(rawsize, b"\0"))
