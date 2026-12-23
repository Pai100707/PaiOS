#!/usr/bin/env bash
# QEMU + SeaBIOS: HDD image boot, ISO boot, menu, enter-to-chainload, countdown auto-boot.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results; mkdir -p $R
tests/mk_fake_bios_disk.sh build/fake-bios.img
run() { # name, extra qemu args..., reads monitor script from stdin
  timeout 60 qemu-system-x86_64 -machine pc -m 128 -display none -monitor stdio -serial null "$@" >/dev/null 2>&1
}
HDD="-drive format=raw,file=build/PaiBoot-1.0.0-dev-x86_64.img,if=ide,index=0 -drive format=raw,file=build/fake-bios.img,if=ide,index=1"
ISO="-cdrom build/PaiBoot-1.0.0-dev-x86_64.iso -boot d -drive format=raw,file=build/fake-bios.img,if=ide,index=0"
( sleep 3; echo "screendump $R/bios_01_menu.ppm"; sleep 1; echo "sendkey ret"; sleep 2; echo "screendump $R/bios_02_chainload.ppm"; sleep 1; echo quit ) | run $HDD
( sleep 10; echo "screendump $R/bios_03_countdown_boot.ppm"; sleep 1; echo quit ) | run $HDD
( sleep 4; echo "screendump $R/bios_04_iso_menu.ppm"; sleep 1; echo "sendkey ret"; sleep 2; echo "screendump $R/bios_05_iso_chainload.ppm"; sleep 1; echo quit ) | run $ISO
python3 - <<'PY'
from PIL import Image
import glob
for f in glob.glob("tests/results/bios_*.ppm"):
    Image.open(f).save(f[:-3] + "png")
PY
rm -f $R/bios_*.ppm; ls $R | grep bios
