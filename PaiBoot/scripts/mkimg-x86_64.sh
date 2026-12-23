#!/usr/bin/env bash
# Build a raw GPT disk image with an ESP holding BOOTX64.EFI (UEFI only for now).
set -euo pipefail
cd "$(dirname "$0")/.."
IMG=build/PaiBoot-dev-x86_64.img
truncate -s 64M "$IMG"
sgdisk -o -n 1:2048:0 -t 1:EF00 -c 1:PAIBOOT-ESP "$IMG" >/dev/null
OFF=$((2048*512))
mkfs.fat -F 32 --offset 2048 -n PAIBOOT "$IMG" >/dev/null
mmd -i "$IMG"@@"$OFF" ::/EFI ::/EFI/BOOT
mcopy -i "$IMG"@@"$OFF" build/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI
echo "built $IMG"
