#!/usr/bin/env bash
# QEMU virt (aarch64) + AAVMF test: detection and chainload. Screens go to tests/results/.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results; mkdir -p $R
tests/mk_fake_os_disk.sh arm64 BOOTAA64.EFI build/fake-os-arm64.img
cp /usr/share/AAVMF/AAVMF_CODE.fd build/aa_code.fd; cp /usr/share/AAVMF/AAVMF_VARS.fd build/aa_vars.fd
truncate -s 64M build/aa_code.fd build/aa_vars.fd
shot() { echo "screendump $R/$1.ppm"; sleep 1; }
(
  sleep 25; shot arm64_01_menu
  echo "sendkey down"; sleep 0.5; echo "sendkey down"; sleep 1; shot arm64_02_select
  echo "sendkey ret"; sleep 8; shot arm64_03_chainload
  echo quit
) | timeout 120 qemu-system-aarch64 -M virt -cpu cortex-a57 -m 512 -display none -monitor stdio -serial null \
  -device ramfb -device qemu-xhci -device usb-kbd \
  -drive if=pflash,format=raw,readonly=on,file=build/aa_code.fd -drive if=pflash,format=raw,file=build/aa_vars.fd \
  -drive if=none,id=d0,format=raw,file=build/PaiBoot-1.0.0-dev-arm64.img -device virtio-blk-pci,drive=d0,bootindex=0 \
  -drive if=none,id=d1,format=raw,file=build/fake-os-arm64.img -device virtio-blk-pci,drive=d1 >/dev/null 2>&1
python3 - <<'PY'
from PIL import Image
import glob
for f in glob.glob("tests/results/arm64_*.ppm"):
    Image.open(f).save(f[:-3]+"png")
PY
rm -f $R/arm64_*.ppm; ls $R
