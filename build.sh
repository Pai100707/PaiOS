#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PROFILE=${1:-}
TARGET=${2:-}
shift 2 || true

usage() {
  cat <<'EOF'
Usage: sudo ./build.sh <desktop|server> <amd64|arm64|armhf> [--workdir DIR]

Builds a Debian 13 PaiOS root filesystem with debootstrap. The first backend
emits a compressed rootfs archive; bootable ISO and Raspberry Pi disk images
are separate backends.
EOF
}

[[ -n "$PROFILE" && -n "$TARGET" ]] || { usage; exit 2; }
[[ "$PROFILE" == desktop || "$PROFILE" == server ]] || { echo "unknown profile: $PROFILE" >&2; usage; exit 2; }
case "$TARGET" in
  amd64) KERNEL=linux-image-amd64 ;;
  arm64) KERNEL=linux-image-arm64; EMULATOR=qemu-aarch64-static ;;
  armhf) KERNEL=linux-image-armmp; EMULATOR=qemu-arm-static ;;
  *) echo "unsupported target: $TARGET" >&2; usage; exit 2 ;;
esac

[[ $(id -u) -eq 0 ]] || { echo "run this builder as root: sudo ./build.sh $PROFILE $TARGET" >&2; exit 1; }
command -v debootstrap >/dev/null || { echo "debootstrap is required" >&2; exit 1; }
command -v xorriso >/dev/null || { echo "xorriso is required" >&2; exit 1; }
command -v mke2fs >/dev/null || { echo "mke2fs is required" >&2; exit 1; }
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
  run_chroot /usr/bin/apt-get install -y --no-install-recommends "${PACKAGES[@]}"
fi

for hook in "$ROOT/distro/live/$PROFILE/config/hooks/normal/"*.hook.chroot; do
  [[ -f "$hook" ]] || continue
  cp "$hook" "$ROOTFS/tmp/paios-hook.sh"
  chmod 0755 "$ROOTFS/tmp/paios-hook.sh"
  run_chroot /bin/sh /tmp/paios-hook.sh
  rm -f "$ROOTFS/tmp/paios-hook.sh"
done

run_chroot apt-get clean
rm -rf "$ROOTFS/var/lib/apt/lists/"*
ARCHIVE="$WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz"
tar --numeric-owner -C "$ROOTFS" -cJf "$ARCHIVE" .

case "$PROFILE" in
  desktop) LABEL=Desktop ;;
  server) LABEL=Server ;;
esac
ARTIFACT_NAME="PaiOS-$TARGET"
ARTIFACT_DIR="$ROOT/build/$LABEL/$ARTIFACT_NAME"
STAGING="$WORKDIR/media"
rm -rf "$STAGING" "$ARTIFACT_DIR"
mkdir -p "$STAGING" "$ARTIFACT_DIR"
cp "$ARCHIVE" "$STAGING/PAIOS-ROOTFS.tar.xz"
printf 'PaiOS %s %s\nArchitecture: %s\nRoot filesystem: PAIOS-ROOTFS.tar.xz\n' \
  "$LABEL" trixie "$TARGET" > "$STAGING/README.txt"

xorriso -as mkisofs -quiet -V "PAIOS-$TARGET" -o "$ARTIFACT_DIR/$ARTIFACT_NAME.iso" "$STAGING"

SIZE_MIB=$(du -sm "$STAGING" | awk '{print $1}')
(( SIZE_MIB < 512 )) && SIZE_MIB=512
BLOCKS=$((SIZE_MIB * 256))
mke2fs -q -F -t ext4 -L "PAIOS-$TARGET" -d "$STAGING" "$ARTIFACT_DIR/$ARTIFACT_NAME.img" "$BLOCKS"

echo "Root filesystem: $WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz"
echo "ISO image: $ARTIFACT_DIR/$ARTIFACT_NAME.iso"
echo "Disk image: $ARTIFACT_DIR/$ARTIFACT_NAME.img"
