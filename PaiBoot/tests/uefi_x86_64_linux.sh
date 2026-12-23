#!/usr/bin/env bash
# QEMU + OVMF: kernel/initramfs/BLS detection and EFI-stub style load options.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results
tests/mk_fake_os_disk.sh x86_64 BOOTX64.EFI build/fake-os-x86_64.img
cp /usr/share/OVMF/OVMF_VARS_4M.fd build/vars.fd
( sleep 8; echo "sendkey ret"; sleep 0.5; echo "screendump $R/x64_06_linux_menu.ppm"; sleep 1
  echo "sendkey ret"; sleep 4; echo "screendump $R/x64_07_linux_child.ppm"; sleep 1; echo quit ) | \
timeout 90 qemu-system-x86_64 -machine q35 -m 256 -display none -monitor stdio -serial null \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=build/vars.fd \
  -drive format=raw,file=build/PaiBoot-1.0.0-dev-x86_64.img -drive format=raw,file=build/fake-os-x86_64.img >/dev/null 2>&1
python3 - <<'PY'
from PIL import Image
for n in ("x64_06_linux_menu","x64_07_linux_child"):
    Image.open(f"tests/results/{n}.ppm").save(f"tests/results/{n}.png")
PY
rm -f $R/x64_0[67]*.ppm
