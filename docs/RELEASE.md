# PaiOS releases

Create or update `CHANGELOG/<version>.md`, then run:

```sh
./release.sh 1.0.0
```

The release script:

1. runs `./script/build-all.sh` and `sudo ./script/build-pi4.sh`;
2. verifies that Desktop and Server `.img` and `.iso` files exist for amd64,
   arm64, and armhf, as well as the Server Pi 4 image;
3. hashes all 13 images and creates a temporary `SHA256SUMS` manifest;
4. creates a draft GitHub release for the existing `PaiOS-v<version>` tag;
5. uploads every image and the checksum manifest as release assets; and
6. publishes the release only after every asset upload succeeds.

Assets at or above GitHub's 2 GiB per-file limit are uploaded in 1900 MiB
numbered `.partNNN` chunks. Join each part set in numeric order to restore the
original image, then verify the files against `SHA256SUMS`. Asset names
replace `/` with `__`; the checksum file retains original paths relative to
`build/`.

Requirements:

- GitHub CLI (`gh`) installed and authenticated with `gh auth login`.
- Root permissions for the debootstrap build.
- An existing `PaiOS-v<version>` tag on the remote.
- Build dependencies described in [`BUILD.md`](BUILD.md).
