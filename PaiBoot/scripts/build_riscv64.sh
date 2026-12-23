#!/usr/bin/env bash
# RISC-V 64 UEFI: LLVM has no PE/COFF target for RISC-V, so build a PIE ELF and wrap it into a PE32+ image.
set -euo pipefail
cd "$(dirname "$0")/.."
O=build/riscv64; rm -rf $O; mkdir -p $O/obj
for f in src/core/*.c src/platform/uefi/*.c; do
  clang --target=riscv64-unknown-elf -march=rv64imac -mabi=lp64 -mcmodel=medany -fPIE -DPAI_ARCH_RISCV64 -Isrc/include \
    -ffreestanding -fno-builtin -fshort-wchar -fno-stack-protector -mno-relax -Wall -Wextra -Werror -O2 \
    -c "$f" -o "$O/obj/$(basename "$f" .c).o"
done
ld.lld -pie --no-dynamic-linker -z norelro -z noexecstack --image-base=0x1000 -e efi_main \
  -o $O/paiboot.elf $O/obj/*.o
python3 scripts/elf2pe.py $O/paiboot.elf $O/BOOTRISCV64.EFI 0x5064
echo "built $O/BOOTRISCV64.EFI"
