#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export LANG=C LC_ALL=C LANGUAGE=C
PROFILE=${1:-}
TARGET=${2:-}
shift 2 || true

usage() {
  cat <<'EOF'
Usage: sudo ./script/build.sh <desktop|server> <amd64|arm64|armhf> [--workdir DIR]

Builds a bootable Debian 13 PaiOS image with debootstrap, systemd-boot, a GPT
partition table, an EFI System Partition, kernel, initramfs, and ext4 rootfs.
EOF
}

[[ -n "$PROFILE" && -n "$TARGET" ]] || { usage; exit 2; }
[[ "$PROFILE" == desktop || "$PROFILE" == server ]] || { echo "unknown profile: $PROFILE" >&2; usage; exit 2; }
case "$PROFILE" in
  desktop) LABEL=Desktop ;;
  server) LABEL=Server ;;
esac
case "$TARGET" in
  amd64) KERNEL=linux-image-amd64 ;;
  arm64) KERNEL=linux-image-arm64; EMULATOR=qemu-aarch64-static ;;
  armhf) KERNEL=linux-image-armmp; EMULATOR=qemu-arm-static ;;
  *) echo "unsupported target: $TARGET" >&2; usage; exit 2 ;;
esac

LOG_DIR="$ROOT/logs/$LABEL/PaiOS-$TARGET"
LOG_FILE="$LOG_DIR/PaiOS-$TARGET.log"
mkdir -p "$LOG_DIR"
exec > >(tee "$LOG_FILE") 2>&1
printf 'PaiOS build: %s %s\nStarted: %s\n\n' "$LABEL" "$TARGET" "$(date -u +%FT%TZ)"

cleanup_wget_logs() {
  find "$ROOT" -type f \( -name 'wget-log' -o -name 'wget-log.[0-9]*' \) -delete 2>/dev/null || true
}
MOUNTED_CHROOT=0
cleanup_chroot_mounts() {
  if (( MOUNTED_CHROOT )); then
    umount -R "$ROOTFS/dev" 2>/dev/null || true
    umount -R "$ROOTFS/sys" 2>/dev/null || true
    umount "$ROOTFS/proc" 2>/dev/null || true
  fi
}
finish_log() {
  local status=$?
  cleanup_chroot_mounts
  printf '\nFinished: %s\nExit code: %s\n' "$(date -u +%FT%TZ)" "$status"
  cleanup_wget_logs
  return "$status"
}
trap finish_log EXIT

[[ $(id -u) -eq 0 ]] || { echo "run this builder as root: sudo ./script/build.sh $PROFILE $TARGET" >&2; exit 1; }
command -v debootstrap >/dev/null || { echo "debootstrap is required" >&2; exit 1; }
[[ -r /usr/share/keyrings/debian-archive-keyring.gpg ]] || {
  echo "debian-archive-keyring is required to verify Debian repository metadata" >&2
  exit 1
}
command -v xorriso >/dev/null || { echo "xorriso is required" >&2; exit 1; }
command -v mke2fs >/dev/null || { echo "mke2fs is required" >&2; exit 1; }
command -v sgdisk >/dev/null || { echo "sgdisk is required" >&2; exit 1; }
command -v mkfs.fat >/dev/null || { echo "mkfs.fat is required" >&2; exit 1; }
command -v mcopy >/dev/null || { echo "mtools (mcopy) is required" >&2; exit 1; }
command -v blkid >/dev/null || { echo "blkid is required" >&2; exit 1; }
if [[ "$TARGET" != amd64 ]]; then
  command -v "$EMULATOR" >/dev/null || {
    echo "$EMULATOR is required for cross-building $TARGET" >&2
    echo "Install qemu-user-static and qemu-user-static-binfmt." >&2
    exit 1
  }
fi

WORKDIR="$ROOT/out/$PROFILE-$TARGET"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir) WORKDIR=${2:?missing directory after --workdir}; shift 2 ;;
    *) echo "unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

ROOTFS="$WORKDIR/rootfs"
rm -rf "$WORKDIR"
mkdir -p "$ROOTFS"

BOOTSTRAP_FLAGS=()
if [[ "$TARGET" != amd64 ]]; then
  BOOTSTRAP_FLAGS+=(--foreign)
fi
debootstrap "${BOOTSTRAP_FLAGS[@]}" \
  --variant=minbase \
  --arch="$TARGET" \
  --components=main,contrib,non-free-firmware \
  --include=ca-certificates,debian-archive-keyring,dbus,systemd,systemd-sysv,apt \
  trixie "$ROOTFS" https://deb.debian.org/debian

if [[ "$TARGET" != amd64 ]]; then
  install -m 0755 "$(command -v "$EMULATOR")" "$ROOTFS/usr/bin/$EMULATOR"
  chroot "$ROOTFS" "/usr/bin/$EMULATOR" /bin/sh /debootstrap/debootstrap --second-stage
fi

printf '%s\n' \
  'deb http://deb.debian.org/debian trixie main contrib non-free-firmware' \
  'deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware' \
  'deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware' \
  > "$ROOTFS/etc/apt/sources.list"

cp -L /etc/resolv.conf "$ROOTFS/etc/resolv.conf" 2>/dev/null || true
mount -t proc proc "$ROOTFS/proc"
mount --rbind /sys "$ROOTFS/sys"
mount --make-rslave "$ROOTFS/sys"
mount --rbind /dev "$ROOTFS/dev"
mount --make-rslave "$ROOTFS/dev"
MOUNTED_CHROOT=1

mapfile -t PACKAGES < <(find "$ROOT/distro/live/common/config/package-lists" "$ROOT/distro/live/$PROFILE/config/package-lists" \
  -type f -name '*.list*' -print0 | xargs -0 awk 'NF && $1 !~ /^#/ { print $1 }' | sort -u)
PACKAGES+=("$KERNEL")

run_chroot() {
  if [[ "$TARGET" == amd64 ]]; then
    chroot "$ROOTFS" "$@"
  else
    local command=$1
    shift
    [[ "$command" == /* ]] || command="/usr/bin/$command"
    chroot "$ROOTFS" "/usr/bin/$EMULATOR" "$command" "$@"
  fi
}

run_chroot apt-get update
if [[ "$TARGET" == amd64 ]]; then
  run_chroot env DEBIAN_FRONTEND=noninteractive /usr/bin/apt-get install -y --no-install-recommends "${PACKAGES[@]}"
else
  run_chroot /usr/bin/env DEBIAN_FRONTEND=noninteractive /usr/bin/apt-get install -y --no-install-recommends "${PACKAGES[@]}"
fi

for hook in "$ROOT/distro/live/common/config/hooks/normal/"*.hook.chroot \
  "$ROOT/distro/live/$PROFILE/config/hooks/normal/"*.hook.chroot; do
  [[ -f "$hook" ]] || continue
  cp "$hook" "$ROOTFS/tmp/paios-hook.sh"
  chmod 0755 "$ROOTFS/tmp/paios-hook.sh"
  run_chroot /bin/sh /tmp/paios-hook.sh
  rm -f "$ROOTFS/tmp/paios-hook.sh"
done

cleanup_chroot_mounts
run_chroot apt-get clean
rm -rf "$ROOTFS/var/lib/apt/lists/"*
ARCHIVE="$WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz"
tar --numeric-owner -C "$ROOTFS" -cJf "$ARCHIVE" .

ARTIFACT_NAME="PaiOS-$TARGET"
ARTIFACT_DIR="$ROOT/build/$LABEL/$ARTIFACT_NAME"
STAGING="$WORKDIR/media"
ESP_IMG="$WORKDIR/esp.fat"
ROOT_IMG="$WORKDIR/root.ext4"
ISO_TREE="$WORKDIR/iso-tree"
rm -rf "$STAGING" "$ISO_TREE" "$ARTIFACT_DIR"
mkdir -p "$STAGING" "$ISO_TREE/EFI/BOOT" "$ARTIFACT_DIR"
cp "$ARCHIVE" "$STAGING/PAIOS-ROOTFS.tar.xz"

case "$TARGET" in
  amd64) EFI_NAME=BOOTX64.EFI; SERIAL_CONSOLE=ttyS0 ;;
  arm64) EFI_NAME=BOOTAA64.EFI; SERIAL_CONSOLE=ttyAMA0 ;;
  armhf) EFI_NAME=BOOTARM.EFI; SERIAL_CONSOLE=ttyAMA0 ;;
esac
KERNEL_PATH=$(find "$ROOTFS/boot" -maxdepth 1 -type f -name 'vmlinuz-*' | sort | tail -n 1)
INITRD_PATH=$(find "$ROOTFS/boot" -maxdepth 1 -type f -name 'initrd.img-*' | sort | tail -n 1)
[[ -n "$KERNEL_PATH" && -n "$INITRD_PATH" ]] || { echo "kernel or initramfs not found" >&2; exit 1; }

ROOT_SIZE_KIB=$(du -sk --apparent-size "$ROOTFS" | awk '{print $1}')
ROOT_SIZE_KIB=$((ROOT_SIZE_KIB * 2 + 1048576))
ROOT_BLOCKS=$(( (ROOT_SIZE_KIB + 3) / 4 ))
mke2fs -q -F -b 4096 -t ext4 -L PAIOSROOT -d "$ROOTFS" "$ROOT_IMG" "$ROOT_BLOCKS"

truncate -s 256M "$ESP_IMG"
mkfs.fat -F 32 -n PAIOS-ESP "$ESP_IMG" >/dev/null
BOOT_EFI=$(find "$ROOTFS/usr/lib/systemd/boot/efi" -type f -name 'systemd-boot*.efi' | sort | head -n 1)
[[ -n "$BOOT_EFI" ]] || { echo "systemd-boot EFI binary not found" >&2; exit 1; }
mmd -i "$ESP_IMG" ::/EFI ::/EFI/BOOT ::/loader ::/loader/entries
mcopy -i "$ESP_IMG" "$BOOT_EFI" "::/EFI/BOOT/$EFI_NAME"
mcopy -i "$ESP_IMG" "$KERNEL_PATH" ::/vmlinuz
mcopy -i "$ESP_IMG" "$INITRD_PATH" ::/initrd.img
printf 'default paios.conf\ntimeout 5\n' > "$WORKDIR/loader.conf"
printf 'title PaiOS %s\nlinux /vmlinuz\ninitrd /initrd.img\noptions root=LABEL=PAIOSROOT rw console=tty0 console=%s,115200n8\n' \
  "$LABEL" "$SERIAL_CONSOLE" > "$WORKDIR/paios.conf"
mcopy -i "$ESP_IMG" "$WORKDIR/loader.conf" ::/loader/loader.conf
mcopy -i "$ESP_IMG" "$WORKDIR/paios.conf" ::/loader/entries/paios.conf

ESP_SECTORS=$((256 * 2048))
ROOT_START=$((2048 + ESP_SECTORS))
ROOT_SECTORS=$((ROOT_BLOCKS * 8))
ROOT_PARTITION_SECTORS=$(( (ROOT_SECTORS + 2047) / 2048 * 2048 ))
ROOT_END=$((ROOT_START + ROOT_PARTITION_SECTORS - 1))
TOTAL_SECTORS=$((ROOT_END + 34))
IMG="$ARTIFACT_DIR/$ARTIFACT_NAME.img"
truncate -s $((TOTAL_SECTORS * 512)) "$IMG"
sgdisk -o \
  -n 1:2048:$((ROOT_START - 1)) -t 1:EF00 -c 1:PAIOS-ESP \
  -n 2:$ROOT_START:$ROOT_END -t 2:8300 -c 2:PAIOS-ROOT "$IMG" >/dev/null
dd if="$ESP_IMG" of="$IMG" bs=512 seek=2048 conv=notrunc status=none
dd if="$ROOT_IMG" of="$IMG" bs=512 seek="$ROOT_START" conv=notrunc status=none

cp "$ESP_IMG" "$ISO_TREE/efiboot.img"
printf 'PaiOS %s %s\nArchitecture: %s\nBoot: systemd-boot\n' "$LABEL" trixie "$TARGET" > "$ISO_TREE/README.txt"
xorriso -as mkisofs -quiet -V "PAIOS-$TARGET" \
  -e efiboot.img -no-emul-boot \
  -append_partition 2 0x83 "$ROOT_IMG" \
  -isohybrid-gpt-basdat -o "$ARTIFACT_DIR/$ARTIFACT_NAME.iso" "$ISO_TREE"

echo "Root filesystem: $WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz"
echo "ISO image: $ARTIFACT_DIR/$ARTIFACT_NAME.iso"
echo "Disk image: $ARTIFACT_DIR/$ARTIFACT_NAME.img"
