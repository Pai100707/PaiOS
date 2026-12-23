# Building PaiOS

The first build path uses Debian `live-build` and creates a reproducible,
profile-specific work directory under `out/`.

Install the builder dependency on Debian:

```sh
sudo apt install live-build debootstrap xorriso
```

Build a Desktop or Server image:

```sh
./build.sh desktop amd64
./build.sh server amd64
./build.sh desktop arm64
./build.sh server armhf
```

The generated files are under `out/<profile>-<architecture>/`. The builder
currently produces generic live images. Raspberry Pi 4 and Raspberry Pi 5
need their board-specific raw image backend before their images are published.

The Desktop hook selects the Plasma Wayland session in SDDM. The Server hook
enables SSH and systemd-resolved without installing a display manager.
