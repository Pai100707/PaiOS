#!/usr/bin/env bash
# Detection test for ia32, arm32 and riscv64 using a fake OS disk per architecture (parallel).
cd "$(dirname "$0")/.."
W=build/t; mkdir -p $W; UNI=build/PaiBoot-1.0.0-dev-universal.img
tests/mk_fake_os_disk.sh ia32 BOOTIA32.EFI $W/fake-ia32.img
tests/mk_fake_os_disk.sh arm32 BOOTARM.EFI $W/fake-arm32.img
tests/mk_fake_os_disk.sh riscv64 BOOTRISCV64.EFI $W/fake-riscv64.img
cp /usr/share/OVMF/OVMF32_VARS_4M.fd $W/s32.vars
cp /usr/share/AAVMF/AAVMF32_CODE.fd $W/s_a32c.fd; cp /usr/share/AAVMF/AAVMF32_VARS.fd $W/s_a32v.fd; truncate -s 64M $W/s_a32c.fd $W/s_a32v.fd
cp /usr/share/qemu-efi-riscv64/RISCV_VIRT_CODE.fd $W/s_rc.fd; cp /usr/share/qemu-efi-riscv64/RISCV_VIRT_VARS.fd $W/s_rv.fd; truncate -s 32M $W/s_rc.fd $W/s_rv.fd
(sleep 16; echo quit) | timeout 60 qemu-system-i386 -machine q35 -m 256 -display none -snapshot -monitor stdio -serial file:$W/s_ia32.ser \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF32_CODE_4M.fd -drive if=pflash,format=raw,file=$W/s32.vars \
  -drive format=raw,file=$UNI -drive format=raw,file=$W/fake-ia32.img >/dev/null 2>&1 &
(sleep 50; echo quit) | timeout 90 qemu-system-arm -M virt,highmem=off -cpu cortex-a15 -m 512 -display none -snapshot -monitor stdio -serial file:$W/s_arm32.ser \
  -drive if=pflash,format=raw,readonly=on,file=$W/s_a32c.fd -drive if=pflash,format=raw,file=$W/s_a32v.fd \
  -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 \
  -drive if=none,id=d1,format=raw,file=$W/fake-arm32.img -device virtio-blk-pci,drive=d1 >/dev/null 2>&1 &
(sleep 80; echo quit) | timeout 120 qemu-system-riscv64 -M virt -cpu rv64 -m 512 -display none -snapshot -monitor stdio -serial file:$W/s_riscv64.ser \
  -drive if=pflash,format=raw,unit=0,readonly=on,file=$W/s_rc.fd -drive if=pflash,format=raw,unit=1,file=$W/s_rv.fd \
  -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 \
  -drive if=none,id=d1,format=raw,file=$W/fake-riscv64.img -device virtio-blk-pci,drive=d1 >/dev/null 2>&1 &
wait; rc=0
for a in ia32 arm32 riscv64; do
  if grep -aq "Windows Boot Manager" $W/s_$a.ser && grep -aq "Shim (Linux) (ubuntu)" $W/s_$a.ser && grep -aq "systemd-boot (systemd)" $W/s_$a.ser && ! grep -aq "evil" $W/s_$a.ser; then echo "PASS scan $a"; else echo "FAIL scan $a"; rc=1; fi
done; exit $rc
