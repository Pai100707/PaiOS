#!/usr/bin/env bash
# Boots a real Ubuntu kernel (EFI stub) through PaiBoot in QEMU + OVMF using a BLS entry; checks the command line.
set -euo pipefail
cd "$(dirname "$0")/.."
W=build/t; mkdir -p $W
if [ ! -f $W/vmlinuz-test ]; then
  mkdir -p $W/kern && (cd $W/kern && apt-get download "$(apt-cache depends linux-image-virtual | awk '/Depends:/{print $2}' | grep -E '^linux-image-[0-9]' | head -1)" >/dev/null 2>&1 && dpkg-deb -x ./*.deb x)
  cp $W/kern/x/boot/vmlinuz-* $W/vmlinuz-test
fi
cp build/PaiBoot-1.0.0-dev-universal.img $W/linux-test.img; T=$W/linux-test.img@@1048576
mcopy -i $T $W/vmlinuz-test ::/vmlinuz-test; mmd -i $T ::/loader ::/loader/entries
printf 'title Kernel test\nlinux /vmlinuz-test\noptions console=ttyS0 panic=-1 root=/dev/null PAIBOOT_TEST=1\n' > $W/test.conf
mcopy -i $T $W/test.conf ::/loader/entries/test.conf
printf "timeout = 2\nrescan_on_startup = true\ndefault = '\\\\vmlinuz-test'\nkernel_options = ''\ndisabled = []\n" > $W/paiboot.toml
mcopy -o -i $T $W/paiboot.toml ::/PAIBOOT/paiboot.toml
cp /usr/share/OVMF/OVMF_VARS_4M.fd $W/lv.fd; rm -f $W/linux.ser
(sleep 45; echo quit) | timeout 90 qemu-system-x86_64 -machine q35 -m 1024 -display none -snapshot -monitor stdio -serial file:$W/linux.ser \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$W/lv.fd \
  -drive format=raw,file=$W/linux-test.img >/dev/null 2>&1
grep -aq "Kernel command line: console=ttyS0 panic=-1 root=/dev/null PAIBOOT_TEST=1" $W/linux.ser && echo "PASS: kernel booted with PaiBoot options" || { echo "FAIL"; exit 1; }
