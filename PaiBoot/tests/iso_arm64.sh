#!/usr/bin/env bash
# QEMU virt + AAVMF: boot the arm64 ISO from a CD-ROM.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results
cp /usr/share/AAVMF/AAVMF_CODE.fd build/aa_code.fd; cp /usr/share/AAVMF/AAVMF_VARS.fd build/aa_vars.fd
truncate -s 64M build/aa_code.fd build/aa_vars.fd
( sleep 30; echo "screendump $R/iso_arm64_01.ppm"; sleep 1; echo quit ) | timeout 120 qemu-system-aarch64 -M virt -cpu cortex-a57 -m 512 \
  -display none -monitor stdio -serial null -device ramfb -device qemu-xhci -device usb-kbd \
  -drive if=pflash,format=raw,readonly=on,file=build/aa_code.fd -drive if=pflash,format=raw,file=build/aa_vars.fd \
  -device virtio-scsi-pci -drive if=none,id=cd,format=raw,media=cdrom,file=build/PaiBoot-1.0.0-dev-arm64.iso -device scsi-cd,drive=cd,bootindex=0 >/dev/null 2>&1
python3 -c "from PIL import Image; Image.open('$R/iso_arm64_01.ppm').save('$R/iso_arm64_01.png')"; rm -f $R/iso_arm64_01.ppm
