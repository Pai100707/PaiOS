#!/usr/bin/env bash
# QEMU + OVMF test: detection, keyboard, countdown, chainload. Screens go to tests/results/.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results; mkdir -p $R
tests/mk_fake_os_disk.sh x86_64 BOOTX64.EFI build/fake-os-x86_64.img
cp /usr/share/OVMF/OVMF_VARS_4M.fd build/vars.fd
shot() { echo "screendump $R/$1.ppm"; sleep 1; }
(
  sleep 8; shot x64_01_menu
  echo "sendkey down"; sleep 0.5; echo "sendkey down"; sleep 1; shot x64_02_select
  echo "sendkey d"; sleep 1; shot x64_03_default
  echo "sendkey ret"; sleep 4; shot x64_04_chainload
  echo quit
) | timeout 90 qemu-system-x86_64 -machine q35 -m 256 -display none -monitor stdio -serial null \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file=build/vars.fd \
  -drive format=raw,file=build/PaiBoot-1.0.0-dev-x86_64.img \
  -drive format=raw,file=build/fake-os-x86_64.img >/dev/null 2>&1
python3 - <<'PY'
from PIL import Image
import glob
for f in glob.glob("tests/results/x64_*.ppm"):
    Image.open(f).save(f[:-3]+"png")
PY
rm -f $R/x64_*.ppm
ls $R
