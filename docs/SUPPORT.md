# PaiOS support and image policy

## Base system

PaiOS uses Debian 13 (Trixie) repositories and packages. Architecture names in package and build configuration use Debian's names: `amd64`, `arm64`, and `armhf`.

## Architecture support

| Debian architecture | PaiOS support | Image policy |
| --- | --- | --- |
| `amd64` | Desktop and Server | PC/laptop installer or live image; headless server image |
| `arm64` | Desktop and Server | Generic ARM image only for tested firmware/platforms; separate Raspberry Pi 4 and Raspberry Pi 5 images |
| `armhf` | Desktop and Server | ARMv7 images for explicitly tested boards |
| `i386` | Not supported | No PaiOS installer or kernel target on Debian 13; 32-bit compatibility applications may run on `amd64` where available |
| `armel` | Not supported | Debian 13 marks this as its last release and it is not a supported PaiOS target |

Architecture support does not guarantee support for every device using that CPU architecture. ARM images must be tested against the board's boot firmware, kernel, device tree, graphics, networking, and storage. Board support is listed by exact model.

## Raspberry Pi

- Raspberry Pi 4: dedicated `arm64` image.
- Raspberry Pi 5: dedicated `arm64` image.
- Raspberry Pi 1, Zero, and Zero W are outside the supported target list.
- Raspberry Pi 2/3 support is not promised by the Pi 4/5 images; add a model only after its boot and hardware path is tested.

## Desktop display stack

KDE Plasma starts in a Wayland session by default. Xwayland may be present to run applications that still require the X11 protocol; it is not the desktop session.

The `armhf` Desktop edition is in scope, but its usability depends on the tested board's memory and graphics support. The Server edition remains headless and does not install or start a display server.

## Release support levels

- **Supported:** image builds and boots on the listed target, and its main hardware functions are checked for that release.
- **Experimental:** image builds, but hardware or upgrade coverage is incomplete; label it clearly and do not imply general device compatibility.
- **Unsupported:** no published image or support claim.

Do not publish a board as supported based only on a successful cross-build.
