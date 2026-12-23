# Building PaiOS

The first build path uses `debootstrap` and creates a Debian 13 root filesystem
archive under `out/`. This works on CachyOS without installing Debian's
`live-build` package.

Install the builder dependency on Debian:

```sh
sudo pacman -S --needed debootstrap xorriso dosfstools mtools gptfdisk \
  qemu-user-static qemu-user-static-binfmt
```

Build a Desktop or Server image (the builder requires root privileges):

```sh
sudo ./script/build.sh desktop amd64
sudo ./script/build.sh server amd64
sudo ./script/build.sh desktop arm64
sudo ./script/build.sh server armhf
```

The generated rootfs archive is under `out/<profile>-<architecture>/`. Each
build also exports a bootable GPT image and an ISO:

```text
build/Desktop/PaiOS-amd64/PaiOS-amd64.iso
build/Desktop/PaiOS-amd64/PaiOS-amd64.img
build/Server/PaiOS-amd64/PaiOS-amd64.iso
build/Server/PaiOS-amd64/PaiOS-amd64.img
```

The images use systemd-boot, place the kernel and initramfs on the EFI System
Partition, and use an ext4 root partition labeled `PAIOSROOT`. Raspberry Pi 4
and Raspberry Pi 5 still need board-specific firmware and device tree support
before their images can be considered hardware-supported.

The Desktop hook selects the Plasma Wayland session in SDDM. The Server hook
enables SSH and systemd-resolved without installing a display manager.

On an `x86_64` CachyOS host, ARM builds use QEMU user emulation and
`debootstrap --foreign`. If the host does not provide the QEMU static binaries,
the ARM target is recorded as failed in its build log.
