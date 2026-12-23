#!/usr/bin/env bash
# Chainload test for ia32, arm32, riscv64: Enter is sent over the serial console; the child instance must draw its menu.
cd "$(dirname "$0")/.."
W=build/t; UNI=build/PaiBoot-1.0.0-dev-universal.img
[ -f $W/fake-ia32.img ] || tests/scan_other_arches.sh >/dev/null
cp /usr/share/OVMF/OVMF32_VARS_4M.fd $W/c32.vars
cp /usr/share/AAVMF/AAVMF32_VARS.fd $W/c_a32v.fd; truncate -s 64M $W/c_a32v.fd
cp /usr/share/qemu-efi-riscv64/RISCV_VIRT_VARS.fd $W/c_rv.fd; truncate -s 32M $W/c_rv.fd
(sleep 14; printf '\r'; sleep 10) | timeout 60 qemu-system-i386 -machine q35 -m 256 -display none -snapshot -monitor none -serial stdio \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF32_CODE_4M.fd -drive if=pflash,format=raw,file=$W/c32.vars \
  -drive format=raw,file=$UNI -drive format=raw,file=$W/fake-ia32.img > $W/c_ia32.ser 2>&1 &
(sleep 45; printf '\r'; sleep 15) | timeout 90 qemu-system-arm -M virt,highmem=off -cpu cortex-a15 -m 512 -display none -snapshot -monitor none -serial stdio \
  -drive if=pflash,format=raw,readonly=on,file=$W/s_a32c.fd -drive if=pflash,format=raw,file=$W/c_a32v.fd \
  -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 \
  -drive if=none,id=d1,format=raw,file=$W/fake-arm32.img -device virtio-blk-pci,drive=d1 > $W/c_arm32.ser 2>&1 &
(sleep 72; printf '\r'; sleep 25) | timeout 120 qemu-system-riscv64 -M virt -cpu rv64 -m 512 -display none -snapshot -monitor none -serial stdio \
  -drive if=pflash,format=raw,unit=0,readonly=on,file=$W/s_rc.fd -drive if=pflash,format=raw,unit=1,file=$W/c_rv.fd \
  -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 \
  -drive if=none,id=d1,format=raw,file=$W/fake-riscv64.img -device virtio-blk-pci,drive=d1 > $W/c_riscv64.ser 2>&1 &
wait; rc=0
for a in ia32 arm32 riscv64; do
  python3 - $W/c_$a.ser <<'PY' && echo "PASS chainload $a" || { echo "FAIL chainload $a"; rc=1; }
import sys
t = open(sys.argv[1], "rb").read().decode("latin1")
i = t.find("- Booting")
sys.exit(0 if i >= 0 and t.find("- Boot Menu", i) > i else 1)
PY
done; exit $rc
