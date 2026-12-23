#!/usr/bin/env bash
# QEMU + OVMF: boot the ISO as CD-ROM and screenshot.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results; mkdir -p $R
cp /usr/share/OVMF/OVMF_VARS_4M.fd build/vars.fd
( sleep 10; echo "screendump $R/iso_x64_01.ppm"; sleep 1; echo quit ) | timeout 60 qemu-system-x86_64 -machine q35 -m 256 \
  -display none -monitor stdio -serial null \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file=build/vars.fd -cdrom build/PaiBoot-1.0.0-dev-x86_64.iso -boot d >/dev/null 2>&1
python3 -c "from PIL import Image; Image.open('$R/iso_x64_01.ppm').save('$R/iso_x64_01.png')"; rm -f $R/iso_x64_01.ppm
