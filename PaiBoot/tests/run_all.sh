#!/usr/bin/env bash
# Runs every boot test in QEMU (two parallel waves) and writes tests/results/SUMMARY.md.
# Needs: qemu-system-{x86,arm,misc}, ovmf, ovmf-ia32, qemu-efi-aarch64 (AAVMF), qemu-efi-riscv64.
set -uo pipefail
cd "$(dirname "$0")/.."
R=tests/results; W=build/t; mkdir -p $R $W; rm -f $R/*.result
V=1.0.0-dev; UNI=build/PaiBoot-$V-universal.img
OVMF=/usr/share/OVMF; AAVMF=/usr/share/AAVMF; RV=/usr/share/qemu-efi-riscv64
tests/mk_fake_os_disk.sh x86_64 BOOTX64.EFI $W/fake-os.img
tests/mk_fake_bios_disk.sh $W/fake-bios.img

res() { echo "$1|$2|$3" > $R/$1.result; }
ser_check() { # name, file, pattern...
  local name=$1 f=$2; shift 2
  for p in "$@"; do grep -aq -- "$p" "$f" || { res "$name" FAIL "missing: $p"; return; }; done
  res "$name" PASS "serial output contains: $*"
}
vga_check() { # name, monitor-dump, pattern...
  local name=$1 f=$2; shift 2
  python3 - "$f" "$@" <<'PY' && res "$name" PASS "text screen contains: $*" || res "$name" FAIL "text screen missing expected text"
import re, sys
b = [int(x, 16) for x in re.findall(r"0x([0-9a-f]{2})", open(sys.argv[1]).read())]
t = bytes(b[0::2]).decode("latin1")
sys.exit(0 if all(p in t for p in sys.argv[2:]) else 1)
PY
}
cp_vars() { cp "$1" "$2"; }

t_uni_bios() {
  ( sleep 4; echo "xp /4000bx 0xb8000"; sleep 1; echo quit ) | timeout 60 qemu-system-x86_64 -machine pc -m 128 -display none -snapshot \
    -monitor stdio -serial null -drive format=raw,file=$UNI,if=ide,index=0 -drive format=raw,file=$W/fake-bios.img,if=ide,index=1 > $W/uni_bios.mon 2>&1
  vga_check uni_bios $W/uni_bios.mon "x86 BIOS" "NTFS"
}
t_iso_bios() {
  ( sleep 14; echo "xp /4000bx 0xb8000"; sleep 1; echo quit ) | timeout 60 qemu-system-x86_64 -machine pc -m 128 -display none \
    -monitor stdio -serial null -snapshot -cdrom build/PaiBoot-$V-x86_64.iso -boot d -drive format=raw,file=$W/fake-bios.img,if=ide,index=0 > $W/iso_bios.mon 2>&1
  # after the 5 s countdown the first entry (fake Windows) is chainloaded
  vga_check iso_bios $W/iso_bios.mon "FAKE WINDOWS BOOTED"
}
t_uni_x64() {
  cp $OVMF/OVMF_VARS_4M.fd $W/x64.vars
  ( sleep 14; echo quit ) | timeout 60 qemu-system-x86_64 -machine q35 -m 256 -display none -snapshot -monitor stdio -serial file:$W/uni_x64.ser \
    -drive if=pflash,format=raw,readonly=on,file=$OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$W/x64.vars \
    -drive format=raw,file=$UNI -drive format=raw,file=$W/fake-os.img > /dev/null 2>&1
  ser_check uni_x64 $W/uni_x64.ser "(x86_64)" "Windows Boot Manager" "Shim (Linux) (ubuntu)" "GRUB (fedora)" "systemd-boot (systemd)"
  if grep -aq "evil" $W/uni_x64.ser; then res uni_x64 FAIL "non-PE file was listed"; fi
}
t_iso_x64() {
  cp $OVMF/OVMF_VARS_4M.fd $W/isox64.vars
  ( sleep 12; echo quit ) | timeout 60 qemu-system-x86_64 -machine q35 -m 256 -display none -monitor stdio -serial file:$W/iso_x64.ser \
    -drive if=pflash,format=raw,readonly=on,file=$OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$W/isox64.vars \
    -cdrom build/PaiBoot-$V-x86_64.iso -boot d > /dev/null 2>&1
  ser_check iso_uefi_x64 $W/iso_x64.ser "(x86_64)"
}
t_uni_ia32() {
  cp $OVMF/OVMF32_VARS_4M.fd $W/ia32.vars
  ( sleep 14; echo quit ) | timeout 60 qemu-system-i386 -machine q35 -m 256 -display none -snapshot -monitor stdio -serial file:$W/uni_ia32.ser \
    -drive if=pflash,format=raw,readonly=on,file=$OVMF/OVMF32_CODE_4M.fd -drive if=pflash,format=raw,file=$W/ia32.vars \
    -drive format=raw,file=$UNI > /dev/null 2>&1
  ser_check uni_ia32 $W/uni_ia32.ser "(ia32)"
}
t_uni_arm64() {
  cp $AAVMF/AAVMF_CODE.fd $W/a64c.fd; cp $AAVMF/AAVMF_VARS.fd $W/a64v.fd; truncate -s 64M $W/a64c.fd $W/a64v.fd
  ( sleep 35; echo quit ) | timeout 90 qemu-system-aarch64 -M virt -cpu cortex-a57 -m 512 -display none -snapshot -monitor stdio -serial file:$W/uni_arm64.ser \
    -drive if=pflash,format=raw,readonly=on,file=$W/a64c.fd -drive if=pflash,format=raw,file=$W/a64v.fd \
    -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 > /dev/null 2>&1
  ser_check uni_arm64 $W/uni_arm64.ser "(arm64)"
}
t_iso_arm64() {
  cp $AAVMF/AAVMF_CODE.fd $W/ia64c.fd; cp $AAVMF/AAVMF_VARS.fd $W/ia64v.fd; truncate -s 64M $W/ia64c.fd $W/ia64v.fd
  ( sleep 35; echo quit ) | timeout 90 qemu-system-aarch64 -M virt -cpu cortex-a57 -m 512 -display none -monitor stdio -serial file:$W/iso_arm64.ser \
    -drive if=pflash,format=raw,readonly=on,file=$W/ia64c.fd -drive if=pflash,format=raw,file=$W/ia64v.fd \
    -device virtio-scsi-pci -drive if=none,id=cd,format=raw,media=cdrom,file=build/PaiBoot-$V-arm64.iso -device scsi-cd,drive=cd,bootindex=0 > /dev/null 2>&1
  ser_check iso_uefi_arm64 $W/iso_arm64.ser "(arm64)"
}
t_uni_arm32() {
  cp $AAVMF/AAVMF32_CODE.fd $W/a32c.fd; cp $AAVMF/AAVMF32_VARS.fd $W/a32v.fd; truncate -s 64M $W/a32c.fd $W/a32v.fd
  ( sleep 45; echo quit ) | timeout 90 qemu-system-arm -M virt,highmem=off -cpu cortex-a15 -m 512 -display none -snapshot -monitor stdio -serial file:$W/uni_arm32.ser \
    -drive if=pflash,format=raw,readonly=on,file=$W/a32c.fd -drive if=pflash,format=raw,file=$W/a32v.fd \
    -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0,bootindex=0 > /dev/null 2>&1
  ser_check uni_arm32 $W/uni_arm32.ser "(arm32)"
}
t_uni_riscv64() {
  cp $RV/RISCV_VIRT_CODE.fd $W/rc.fd; cp $RV/RISCV_VIRT_VARS.fd $W/rv.fd; truncate -s 32M $W/rc.fd $W/rv.fd
  ( sleep 70; echo quit ) | timeout 120 qemu-system-riscv64 -M virt -cpu rv64 -m 512 -display none -snapshot -monitor stdio -serial file:$W/uni_riscv64.ser \
    -drive if=pflash,format=raw,unit=0,readonly=on,file=$W/rc.fd -drive if=pflash,format=raw,unit=1,file=$W/rv.fd \
    -drive if=none,id=d0,format=raw,file=$UNI -device virtio-blk-pci,drive=d0 > /dev/null 2>&1
  ser_check uni_riscv64 $W/uni_riscv64.ser "(riscv64)"
}
t_config() {
  if tests/uefi_x86_64_config.sh > $W/config.log 2>&1; then res config_save_boot_manager PASS "paiboot.toml written with timeout and disabled entry"
  else res config_save_boot_manager FAIL "see $W/config.log"; fi
}

wave_failed=0
run_wave() {
  local t pid failed=0
  for t in "$@"; do "$t" & pids+=("$!"); done
  for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
  pids=()
  return "$failed"
}
pids=()
echo "wave 1"; run_wave t_uni_bios t_iso_bios t_uni_x64 t_iso_x64 t_uni_ia32 || wave_failed=1
echo "wave 2"; run_wave t_uni_arm64 t_iso_arm64 t_uni_arm32 t_uni_riscv64 || wave_failed=1
echo "wave 3 (timing sensitive, runs alone)"; t_config

if [ "${1:-}" = "--extra" ]; then
  echo "extra tests (slow)"
  for t in scan_other_arches chainload_other_arches linux_boot; do
    if tests/$t.sh > $W/$t.log 2>&1; then res extra_$t PASS "$(tr '\n' ' ' < $W/$t.log | cut -c1-120)"; else res extra_$t FAIL "see $W/$t.log"; wave_failed=1; fi
  done
fi
{
  echo "# Test summary (run $(date -u +%F))"; echo; echo "| test | result | detail |"; echo "|---|---|---|"
  for f in $R/*.result; do IFS='|' read -r n s d < $f; echo "| $n | $s | $d |"; done
} > $R/SUMMARY.md
cat $R/SUMMARY.md
if grep -q "| FAIL |" "$R/SUMMARY.md" || [ "$wave_failed" -ne 0 ]; then exit 1; fi
