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
  arm64) KERNEL=linux-image-arm64 ;;
  armhf) KERNEL=linux-image-armmp ;;
  *) echo "unsupported target: $TARGET" >&2; usage; exit 2 ;;
esac

[[ $(id -u) -eq 0 ]] || { echo "run this builder as root: sudo ./build.sh $PROFILE $TARGET" >&2; exit 1; }
command -v debootstrap >/dev/null || { echo "debootstrap is required" >&2; exit 1; }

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

debootstrap \
  --variant=minbase \
  --arch="$TARGET" \
  --components=main,contrib,non-free-firmware \
  --include=ca-certificates,dbus,systemd,systemd-sysv,apt \
  trixie "$ROOTFS" https://deb.debian.org/debian

printf '%s\n' \
  'deb http://deb.debian.org/debian trixie main contrib non-free-firmware' \
  'deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware' \
  'deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware' \
  > "$ROOTFS/etc/apt/sources.list"

cp -L /etc/resolv.conf "$ROOTFS/etc/resolv.conf" 2>/dev/null || true

mapfile -t PACKAGES < <(find "$ROOT/distro/live/common/config/package-lists" "$ROOT/distro/live/$PROFILE/config/package-lists" \
  -type f -name '*.list*' -print0 | xargs -0 awk 'NF && $1 !~ /^#/ { print $1 }' | sort -u)
PACKAGES+=("$KERNEL")

chroot "$ROOTFS" apt-get update
chroot "$ROOTFS" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${PACKAGES[@]}"

for hook in "$ROOT/distro/live/$PROFILE/config/hooks/normal/"*.hook.chroot; do
  [[ -f "$hook" ]] || continue
  cp "$hook" "$ROOTFS/tmp/paios-hook.sh"
  chmod 0755 "$ROOTFS/tmp/paios-hook.sh"
  chroot "$ROOTFS" /tmp/paios-hook.sh
  rm -f "$ROOTFS/tmp/paios-hook.sh"
done

chroot "$ROOTFS" apt-get clean
rm -rf "$ROOTFS/var/lib/apt/lists/"*
tar --numeric-owner -C "$ROOTFS" -cJf "$WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz" .

echo "Root filesystem: $WORKDIR/paios-$PROFILE-$TARGET-rootfs.tar.xz"
