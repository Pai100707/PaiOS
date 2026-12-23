# Building PaiOS

The first build path uses `debootstrap` and creates a Debian 13 root filesystem
archive under `out/`. This works on CachyOS without installing Debian's
`live-build` package.

Install the builder dependency on Debian:

```sh
sudo pacman -S --needed debootstrap xorriso qemu-user-static qemu-user-static-binfmt
```

Build a Desktop or Server image:

```sh
sudo ./build.sh desktop amd64
sudo ./build.sh server amd64
./build.sh desktop arm64
./build.sh server armhf
```

The generated rootfs archive is under `out/<profile>-<architecture>/`. Each
build also exports two artifacts:

```text
build/Desktop/PaiOS-amd64/PaiOS-amd64.iso
build/Desktop/PaiOS-amd64/PaiOS-amd64.img
build/Server/PaiOS-amd64/PaiOS-amd64.iso
build/Server/PaiOS-amd64/PaiOS-amd64.img
```

The ISO and IMG currently contain the PaiOS rootfs archive and build metadata.
They are package artifacts, not bootable installers yet. Raspberry Pi 4 and
Raspberry Pi 5 need their board-specific boot image backend before their
images are published as bootable media.

The Desktop hook selects the Plasma Wayland session in SDDM. The Server hook
enables SSH and systemd-resolved without installing a display manager.

On an `x86_64` CachyOS host, ARM builds use QEMU user emulation and
`debootstrap --foreign`. If the host does not provide the QEMU static binaries,
the ARM target is recorded as failed in its build log.
