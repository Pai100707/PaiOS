# PaiOS

PaiOS is a Debian 13 based operating system with separate Desktop and Server editions.

## Editions

- **Desktop:** KDE Plasma with a Wayland session as the default.
- **Server:** headless by default. It does not start an X11 or Wayland display session.
- **Raspberry Pi:** dedicated ARM64 images for Raspberry Pi 4 and Raspberry Pi 5.

## Supported targets

| Target | Desktop | Server | Notes |
| --- | --- | --- | --- |
| `amd64` (x86_64) | Yes | Yes | Standard PC and laptop images |
| `arm64` | Yes | Yes | Includes dedicated Raspberry Pi 4 and 5 images |
| `armhf` (32-bit ARM / ARMv7) | Yes | Yes | ARM32 target; board-specific images may be needed |
| `i386` (32-bit x86) | No | No | Debian 13 does not provide an official i386 installer or kernel |

See [the support and image policy](docs/SUPPORT.md) for the boundaries of each target.

## Project status

The first image builder is available through [`script/build.sh`](script/build.sh). It builds
Debian 13 live images for the Desktop and Server profiles on `amd64`, `arm64`,
and `armhf`. See [`docs/BUILD.md`](docs/BUILD.md) and
[`distro/targets.md`](distro/targets.md).
