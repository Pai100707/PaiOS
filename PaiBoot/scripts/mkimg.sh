#!/usr/bin/env bash
# Usage: mkimg.sh <arch> <efi-name> <version>. Raw GPT disk image with an ESP.
set -euo pipefail
cd "$(dirname "$0")/.."
ARCH=$1; EFI=$2; VER=$3
IMG=build/PaiBoot-$VER-$ARCH.img
rm -f "$IMG"; truncate -s 64M "$IMG"
if [ "$ARCH" = x86_64 ]; then
  # GPT: BIOS boot partition (stage 2 at LBA 34) + ESP; stage 1 goes into the protective MBR
  sgdisk -o "$IMG" >/dev/null
  sgdisk --set-alignment=1 -n 1:34:2047 -t 1:EF02 -c 1:BIOSBOOT -n 2:2048:0 -t 2:EF00 -c 2:PAIBOOT-ESP "$IMG" >/dev/null
  dd if=build/bios/stage1.bin of="$IMG" bs=440 count=1 conv=notrunc status=none
  dd if=build/bios/stage2.bin of="$IMG" bs=512 seek=34 conv=notrunc status=none
else
  sgdisk -o -n 1:2048:0 -t 1:EF00 -c 1:PAIBOOT-ESP "$IMG" >/dev/null
fi
OFF=$((2048*512))
mkfs.fat -F 32 --offset 2048 -n PAIBOOT "$IMG" >/dev/null
mmd -i "$IMG"@@"$OFF" ::/EFI ::/EFI/BOOT ::/PAIBOOT
mcopy -i "$IMG"@@"$OFF" "build/$ARCH/$EFI" "::/EFI/BOOT/$EFI"
mcopy -i "$IMG"@@"$OFF" config/paiboot.toml ::/PAIBOOT/paiboot.toml
echo "built $IMG"
