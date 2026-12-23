#!/usr/bin/env bash
# Usage: mk_fake_os_disk.sh <arch> <efi-name> <out.img>. Disk with fake OS entries (copies of PaiBoot itself).
set -euo pipefail
cd "$(dirname "$0")/.."
ARCH=$1; EFI=$2; IMG=$3
rm -f "$IMG"; truncate -s 48M "$IMG"
sgdisk -o -n 1:2048:0 -t 1:EF00 "$IMG" >/dev/null
O=$((2048*512)); T="$IMG@@$O"
mkfs.fat -F 32 --offset 2048 "$IMG" >/dev/null
mmd -i "$T" ::/EFI ::/EFI/Microsoft ::/EFI/Microsoft/Boot ::/EFI/ubuntu ::/EFI/fedora ::/EFI/systemd ::/EFI/Linux ::/EFI/BOOT ::/boot ::/loader ::/loader/entries
S=build/$ARCH/$EFI; SUF=${EFI#BOOT}; SUF=${SUF,,}; SUF=${SUF%.efi}
mcopy -i "$T" "$S" ::/EFI/Microsoft/Boot/bootmgfw.efi
mcopy -i "$T" "$S" ::/EFI/ubuntu/shim$SUF.efi
mcopy -i "$T" "$S" ::/EFI/ubuntu/grub$SUF.efi
mcopy -i "$T" "$S" ::/EFI/fedora/grub$SUF.efi
mcopy -i "$T" "$S" ::/EFI/systemd/systemd-boot$SUF.efi
mcopy -i "$T" "$S" ::/EFI/Linux/arch-6.12.efi
mcopy -i "$T" "$S" ::/EFI/BOOT/$EFI
# a non-EFI file that must be rejected by the PE check
echo "not an image" > build/junk.efi; mcopy -i "$T" build/junk.efi ::/EFI/fedora/evil.efi
S=build/$ARCH/$EFI
mcopy -i "$T" "$S" ::/boot/vmlinuz-linux
mcopy -i "$T" "$S" ::/vmlinuz-bls
echo initrd > build/initrd.bin
mcopy -i "$T" build/initrd.bin ::/boot/initramfs-linux.img
mcopy -i "$T" build/initrd.bin ::/boot/initramfs-linux-fallback.img
mcopy -i "$T" build/initrd.bin ::/initrd-bls.img
printf 'title Fake BLS Linux\nlinux /vmlinuz-bls\ninitrd /initrd-bls.img\noptions root=/dev/vda2 quiet\n' > build/fake.conf
mcopy -i "$T" build/fake.conf ::/loader/entries/fake.conf
