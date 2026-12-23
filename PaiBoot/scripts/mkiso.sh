#!/usr/bin/env bash
# Usage: mkiso.sh <arch> <efi-name> <version>. UEFI El Torito ISO (GPT hybrid for USB writing).
set -euo pipefail
cd "$(dirname "$0")/.."
ARCH=$1; EFI=$2; VER=$3
ISO=build/PaiBoot-$VER-$ARCH.iso
W=build/iso-$ARCH; rm -rf "$W"; mkdir -p "$W/root/EFI/BOOT" "$W/root/PAIBOOT"
cp "build/$ARCH/$EFI" "$W/root/EFI/BOOT/$EFI"
cp config/paiboot.toml "$W/root/PAIBOOT/paiboot.toml"
# El Torito EFI system image
truncate -s 8M "$W/efiboot.img"; mkfs.fat -F 12 -n PAIBOOT "$W/efiboot.img" >/dev/null
mmd -i "$W/efiboot.img" ::/EFI ::/EFI/BOOT ::/PAIBOOT
mcopy -i "$W/efiboot.img" "build/$ARCH/$EFI" "::/EFI/BOOT/$EFI"
mcopy -i "$W/efiboot.img" config/paiboot.toml ::/PAIBOOT/paiboot.toml
cp "$W/efiboot.img" "$W/root/efiboot.img"
rm -f "$ISO"
BIOS_ARGS=()
if [ "$ARCH" = x86_64 ]; then
  cp build/bios/bios-cd.img "$W/root/bios.img"
  SECT=$(( $(stat -c %s build/bios/bios-cd.img) / 512 ))
  BIOS_ARGS=(-b bios.img -no-emul-boot -boot-load-size "$SECT" -eltorito-alt-boot)
fi
xorriso -as mkisofs -quiet -V PAIBOOT -o "$ISO" "${BIOS_ARGS[@]}" \
  -e efiboot.img -no-emul-boot -isohybrid-gpt-basdat "$W/root"
echo "built $ISO"
