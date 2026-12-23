#!/usr/bin/env python3
"""Set the COFF machine field of a PE image. Usage: pe_set_machine.py file.efi 0x1c2"""
import struct, sys
path, machine = sys.argv[1], int(sys.argv[2], 0)
b = bytearray(open(path, "rb").read())
pe = struct.unpack_from("<I", b, 0x3C)[0]
assert b[pe:pe + 4] == b"PE\0\0"
struct.pack_into("<H", b, pe + 4, machine)
open(path, "wb").write(b)
