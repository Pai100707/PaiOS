# PaiOS image targets

The first image builder uses `debootstrap` to create Debian 13 (Trixie) images.

| Profile | amd64 | arm64 | armhf |
| --- | --- | --- | --- |
| Desktop | live ISO | generic ARM live image | ARMv7 live image |
| Server | live ISO | generic ARM live image | ARMv7 live image |

Raspberry Pi 4 and Raspberry Pi 5 are `arm64` targets, but they need a board
image backend with the correct boot firmware, device tree, kernel and storage
layout. The generic arm64 profile is intentionally kept separate from those
raw disk images.

Desktop starts KDE Plasma through SDDM with the Wayland session selected.
Xwayland remains available for applications that still need the X11 protocol.
Server installs no display manager and starts headless.

`i386` is not a target. Debian 13 does not provide a regular i386 installer or
kernel target.
