#!/usr/bin/env bash
# Usage: mkuniversal.sh <version>. One GPT image that boots: BIOS x86, UEFI x64/ia32/arm64/arm32/riscv64,
# and Raspberry Pi 4 (EDK2 firmware in third_party/rpi4, untested on hardware).
set -euo pipefail
cd "$(dirname "$0")/.."
VER=$1; IMG=build/PaiBoot-$VER-universal.img
for f in build/x86_64/BOOTX64.EFI build/ia32/BOOTIA32.EFI build/arm64/BOOTAA64.EFI build/arm32/BOOTARM.EFI \
         build/riscv64/BOOTRISCV64.EFI build/bios/stage1.bin build/bios/stage2.bin; do
  [ -f "$f" ] || { echo "missing $f (run ./build.sh --all first)" >&2; exit 1; }
done
rm -f "$IMG"; truncate -s 128M "$IMG"
# Partition 1 = ESP (first FAT partition, as the Pi boot ROM expects); partition 2 = BIOS boot area at LBA 34
sgdisk -o "$IMG" >/dev/null
sgdisk --set-alignment=1 -n 2:34:2047 -t 2:EF02 -c 2:BIOSBOOT -n 1:2048:0 -t 1:EF00 -c 1:PAIBOOT-ESP "$IMG" >/dev/null
dd if=build/bios/stage1.bin of="$IMG" bs=440 count=1 conv=notrunc status=none
dd if=build/bios/stage2.bin of="$IMG" bs=512 seek=34 conv=notrunc status=none
OFF=$((2048*512)); T="$IMG@@$OFF"
mkfs.fat -F 32 --offset 2048 -n PAIBOOT "$IMG" >/dev/null
mmd -i "$T" ::/EFI ::/EFI/BOOT ::/PAIBOOT
for f in build/x86_64/BOOTX64.EFI build/ia32/BOOTIA32.EFI build/arm64/BOOTAA64.EFI build/arm32/BOOTARM.EFI build/riscv64/BOOTRISCV64.EFI; do
  mcopy -i "$T" "$f" ::/EFI/BOOT/
done
mcopy -i "$T" config/paiboot.toml ::/PAIBOOT/paiboot.toml
if [ -d third_party/rpi4 ]; then mcopy -s -i "$T" third_party/rpi4/* ::/; fi
echo "built $IMG"
