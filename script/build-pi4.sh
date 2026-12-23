#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
WORKDIR="$ROOT/out/server-arm64"
ROOTFS="$WORKDIR/rootfs"
ROOT_IMG="$WORKDIR/root.ext4"
PI_ROOT_IMG="$WORKDIR/pi4-root.ext4"
BOOT_IMG="$WORKDIR/pi4-boot.fat"
OUTPUT_DIR="$ROOT/build/Server/PaiOS-rpi4"
IMAGE="$OUTPUT_DIR/PaiOS-rpi4.img"

[[ $(id -u) -eq 0 ]] || { echo "run this builder as root" >&2; exit 1; }
for command in debugfs mkfs.fat mcopy mmd sfdisk tune2fs; do
  command -v "$command" >/dev/null || { echo "$command is required" >&2; exit 1; }
done

[[ -d "$ROOTFS" && -f "$ROOT_IMG" ]] || {
  echo "build the Server arm64 image first" >&2
  exit 1
}

FIRMWARE="$ROOTFS/usr/lib/raspi-firmware"
[[ -d "$FIRMWARE" ]] || { echo "raspi-firmware is missing from the Server arm64 rootfs" >&2; exit 1; }

KERNEL=$(find "$ROOTFS/boot" -maxdepth 1 -type f -name 'vmlinuz-*' | sort | tail -n 1)
INITRD=$(find "$ROOTFS/boot" -maxdepth 1 -type f -name 'initrd.img-*' | sort | tail -n 1)
DTB=$(find "$ROOTFS/usr/lib" -type f -path '*/broadcom/bcm2711-rpi-4-b.dtb' | sort | tail -n 1)
[[ -n "$KERNEL" && -n "$INITRD" && -n "$DTB" ]] || {
  echo "Pi 4 kernel, initramfs, or device tree not found" >&2
  exit 1
}

ROOT_BLOCKS=$(tune2fs -l "$ROOT_IMG" | awk -F: '/^Block count:/ { gsub(/[[:space:]]/, "", $2); print $2 }')
[[ "$ROOT_BLOCKS" =~ ^[0-9]+$ ]] || { echo "could not read root filesystem block count" >&2; exit 1; }
ROOT_BLOCK_SIZE=$(tune2fs -l "$ROOT_IMG" | awk -F: '/^Block size:/ { gsub(/[[:space:]]/, "", $2); print $2 }')
[[ "$ROOT_BLOCK_SIZE" =~ ^[0-9]+$ ]] && (( ROOT_BLOCK_SIZE % 512 == 0 )) || {
  echo "could not read a valid root filesystem block size" >&2
  exit 1
}

cp --reflink=auto "$ROOT_IMG" "$PI_ROOT_IMG"
printf 'LABEL=PAIOSROOT / ext4 defaults,noatime 0 1\nLABEL=PAIOSBOOT /boot/firmware vfat defaults 0 2\n' \
  > "$WORKDIR/fstab.pi4"
debugfs -w -R 'rm /etc/fstab' "$PI_ROOT_IMG" >/dev/null
debugfs -w -R "write $WORKDIR/fstab.pi4 /etc/fstab" "$PI_ROOT_IMG" >/dev/null

ESP_SECTORS=$((256 * 2048))
ROOT_START=$((2048 + ESP_SECTORS))
ROOT_SECTORS=$((ROOT_BLOCKS * ROOT_BLOCK_SIZE / 512))
ROOT_PARTITION_SECTORS=$(( (ROOT_SECTORS + 2047) / 2048 * 2048 ))
TOTAL_SECTORS=$((ROOT_START + ROOT_PARTITION_SECTORS))

mkdir -p "$OUTPUT_DIR"
truncate -s 256M "$BOOT_IMG"
mkfs.fat -F 32 -n PAIOSBOOT "$BOOT_IMG" >/dev/null
mcopy -s -i "$BOOT_IMG" "$FIRMWARE"/* ::/
mcopy -i "$BOOT_IMG" "$KERNEL" ::/kernel8.img
mcopy -i "$BOOT_IMG" "$INITRD" ::/initrd.img
mcopy -i "$BOOT_IMG" "$DTB" ::/bcm2711-rpi-4-b.dtb

printf '[all]\narm_64bit=1\nkernel=kernel8.img\ndevice_tree=bcm2711-rpi-4-b.dtb\ninitramfs initrd.img followkernel\nenable_uart=1\ndtoverlay=disable-bt\n' \
  > "$WORKDIR/config.txt"
printf 'console=serial0,115200 console=tty1 root=LABEL=PAIOSROOT rootwait rw fsck.repair=yes\n' \
  > "$WORKDIR/cmdline.txt"
mcopy -i "$BOOT_IMG" "$WORKDIR/config.txt" ::/config.txt
mcopy -i "$BOOT_IMG" "$WORKDIR/cmdline.txt" ::/cmdline.txt

truncate -s $((TOTAL_SECTORS * 512)) "$IMAGE"
sfdisk "$IMAGE" <<EOF
label: dos
label-id: 0x5041494f
unit: sectors
sector-size: 512

start=2048, size=$ESP_SECTORS, type=c, bootable
start=$ROOT_START, size=$ROOT_PARTITION_SECTORS, type=83
EOF
dd if="$BOOT_IMG" of="$IMAGE" bs=512 seek=2048 conv=notrunc status=none
dd if="$PI_ROOT_IMG" of="$IMAGE" bs=512 seek="$ROOT_START" conv=notrunc status=none
sync

echo "Raspberry Pi 4 Server image: $IMAGE"
echo "Image size: $(stat -c %s "$IMAGE") bytes"
