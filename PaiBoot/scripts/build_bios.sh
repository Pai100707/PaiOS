#!/usr/bin/env bash
# Builds the Legacy BIOS stages into build/bios/: stage1.bin (HDD), stage2.bin, bios-cd.img (El Torito).
set -euo pipefail
cd "$(dirname "$0")/.."
B=build/bios; rm -rf $B; mkdir -p $B
S=src/platform/bios
gcc -m16 -march=i386 -ffreestanding -fno-pic -fno-pie -Os -Wall -Wextra -Werror -fno-asynchronous-unwind-tables \
  -fno-stack-protector -fno-builtin -fno-tree-loop-distribute-patterns -mno-sse -c $S/main.c -o $B/main.o
gcc -m16 -c $S/start.S -o $B/start.o
ld -m elf_i386 -z noexecstack --no-warn-rwx-segments -nostdlib -T $S/link.ld -o $B/stage2.elf $B/start.o $B/main.o
# keep only code and data: newer binutils add note sections that would bloat a flat binary
objcopy -O binary -j .text -j .rodata -j .data $B/stage2.elf $B/stage2.raw
SIZE=$(stat -c %s $B/stage2.raw); PADDED=$(( (SIZE + 511) / 512 * 512 ))
[ $PADDED -lt 30000 ] || { echo "stage2 too large ($PADDED)" >&2; exit 1; }
truncate -s $PADDED $B/stage2.raw; mv $B/stage2.raw $B/stage2.bin
SECT=$((PADDED / 512))
# stage 1 for HDD: stage 2 lives in the BIOS boot partition at LBA 34
as --32 --defsym STAGE2_LBA=34 --defsym STAGE2_SECTORS=$SECT $S/stage1.S -o $B/stage1.o
ld -m elf_i386 -z noexecstack --no-warn-rwx-segments -Ttext=0x7C00 -o $B/stage1.elf $B/stage1.o
objcopy -O binary -j .text $B/stage1.elf $B/stage1.bin
S1=$(stat -c %s $B/stage1.bin)
[ "$S1" -le 440 ] || { echo "stage1 too large ($S1 bytes)" >&2; exit 1; }
# stage 1 for CD: one sector followed by stage 2
as --32 --defsym STAGE2_SIZE=$PADDED $S/stage1cd.S -o $B/stage1cd.o
ld -m elf_i386 -z noexecstack --no-warn-rwx-segments -Ttext=0x7C00 -o $B/stage1cd.elf $B/stage1cd.o
objcopy -O binary -j .text $B/stage1cd.elf $B/stage1cd.raw
truncate -s 512 $B/stage1cd.raw
cat $B/stage1cd.raw $B/stage2.bin > $B/bios-cd.img
echo "built BIOS stages: stage2 $PADDED bytes ($SECT sectors)"
