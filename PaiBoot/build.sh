#!/usr/bin/env bash
# PaiBoot build entry point. See docs/BUILD.md.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=1.0.0-dev
ARCHES=""; DO_IMG=0; DO_ISO=0; DO_UNI=0
while [ $# -gt 0 ]; do case "$1" in
  --arch) ARCHES="$ARCHES $2"; shift;;
  --all) ARCHES="x86_64 ia32 arm64 arm32 riscv64";;
  --img) DO_IMG=1;; --iso) DO_ISO=1;;
  --universal) ARCHES="x86_64 ia32 arm64 arm32 riscv64"; DO_UNI=1;;
  --clean) rm -rf build; exit 0;;
  -h|--help) sed -n '2,3p' "$0"; echo "options: --arch <x86_64|ia32|arm64|arm32|riscv64> --all --img --iso --clean"; exit 0;;
  *) echo "unknown option: $1" >&2; exit 2;; esac; shift; done
[ -n "$ARCHES" ] || ARCHES=x86_64
SRCS="src/core/*.c src/platform/uefi/*.c"
for ARCH in $ARCHES; do
  case "$ARCH" in
    x86_64) TARGET=x86_64-unknown-windows; MACHINE=x64; DEF=PAI_ARCH_X86_64; EXTRA="-mno-red-zone"; EFI=BOOTX64.EFI;;
    arm64)  TARGET=aarch64-unknown-windows; MACHINE=arm64; DEF=PAI_ARCH_ARM64; EXTRA=""; EFI=BOOTAA64.EFI;;
    ia32)   TARGET=i686-unknown-windows; MACHINE=x86; DEF=PAI_ARCH_IA32; EXTRA="-mno-sse -mno-mmx"; EFI=BOOTIA32.EFI;;
    arm32)  TARGET=thumbv7-unknown-windows; MACHINE=arm; DEF=PAI_ARCH_ARM32; EXTRA="-fno-vectorize -fno-slp-vectorize -mno-implicit-float -mfpu=none"; EFI=BOOTARM.EFI;;
    riscv64) scripts/build_riscv64.sh; EFI=BOOTRISCV64.EFI
      if [ "$DO_IMG" = 1 ]; then scripts/mkimg.sh riscv64 "$EFI" "$VERSION"; fi; continue;;
    *) echo "architecture '$ARCH' is not supported yet" >&2; exit 1;;
  esac
  EXTRA="$EXTRA ${PAI_EXTRA_CFLAGS:-}"
  OUT=build/$ARCH; rm -rf "$OUT"; mkdir -p "$OUT/obj"
  for f in $SRCS; do
    clang --target=$TARGET -D$DEF -Isrc/include -ffreestanding -fno-builtin -fshort-wchar $EXTRA \
      -fno-stack-protector -Wall -Wextra -Werror -O2 -c "$f" -o "$OUT/obj/$(basename "$f" .c).o"
  done
  lld-link /subsystem:efi_application /entry:efi_main /machine:$MACHINE /nodefaultlib \
    /out:"$OUT/$EFI" "$OUT"/obj/*.o >/dev/null
  # UEFI ARM32 images use machine type 0x01C2 (ARMTHUMB_MIXED), not the 0x01C4 lld-link writes
  [ "$ARCH" = arm32 ] && python3 scripts/pe_set_machine.py "$OUT/$EFI" 0x1c2
  echo "built $OUT/$EFI"
  if [ "$ARCH" = x86_64 ] && { [ "$DO_IMG" = 1 ] || [ "$DO_ISO" = 1 ]; }; then scripts/build_bios.sh; fi
  if [ "$DO_IMG" = 1 ]; then scripts/mkimg.sh "$ARCH" "$EFI" "$VERSION"; fi
  if [ "$DO_ISO" = 1 ] && { [ "$ARCH" = x86_64 ] || [ "$ARCH" = arm64 ]; }; then scripts/mkiso.sh "$ARCH" "$EFI" "$VERSION"; fi
done
if [ "$DO_UNI" = 1 ]; then
  [ -f build/bios/stage2.bin ] || scripts/build_bios.sh
  scripts/mkuniversal.sh "$VERSION"
fi
