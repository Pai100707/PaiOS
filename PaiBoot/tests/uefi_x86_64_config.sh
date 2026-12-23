#!/usr/bin/env bash
# QEMU + OVMF: Boot Manager toggle, timeout change and Save; verifies the written file.
set -euo pipefail
cd "$(dirname "$0")/.."
R=tests/results
tests/mk_fake_os_disk.sh x86_64 BOOTX64.EFI build/fake-os-x86_64.img
cp /usr/share/OVMF/OVMF_VARS_4M.fd build/vars.fd
k() { echo "sendkey $1"; sleep 0.5; }
(
  sleep 8
  for i in 1 2 3 4 5 6 7 8; do k down; done    # Boot Manager (8 detected entries)
  k ret; k ret; k esc                        # toggle first entry, back
  k down; k ret                              # Settings
  k right; k right; k right                  # timeout 5 -> 8
  k down; k down; k down; k ret; sleep 1       # Save (4th item)
  echo "screendump $R/x64_05_saved.ppm"; sleep 1
  echo quit
) | timeout 90 qemu-system-x86_64 -machine q35 -m 256 -display none -monitor stdio -serial null \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=build/vars.fd \
  -drive format=raw,file=build/PaiBoot-1.0.0-dev-x86_64.img -drive format=raw,file=build/fake-os-x86_64.img >/dev/null 2>&1
python3 -c "from PIL import Image; Image.open('$R/x64_05_saved.ppm').save('$R/x64_05_saved.png')"; rm -f $R/x64_05_saved.ppm
for img in build/fake-os-x86_64.img build/PaiBoot-1.0.0-dev-x86_64.img; do
  if mcopy -i "$img"@@1048576 ::/PAIBOOT/paiboot.toml - 2>/dev/null | grep -q "timeout = 8"; then
    echo "saved config found in $img:"; mcopy -i "$img"@@1048576 ::/PAIBOOT/paiboot.toml -; exit 0
  fi
done
echo "FAIL: saved config not found"; exit 1
