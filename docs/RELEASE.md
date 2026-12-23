# PaiOS releases

Create or update `CHANGELOG/<version>.md`, then run:

```sh
./release.sh 0.1.0
```

The release script:

1. runs `./script/build-all.sh`;
2. each `build.sh` invocation writes its log to `logs/<Profile>/PaiOS-<Architecture>/PaiOS-<Architecture>.log`;
3. hashes every generated file under `build/` with SHA-256;
4. writes `build/SHA256SUMS`;
5. creates Git tag `v<version>` on `main`;
6. uses `CHANGELOG/<version>.md` as the GitHub release description; and
7. uploads every file from `build/`, plus `SHA256SUMS`, as release assets.

Because GitHub release assets cannot contain directory paths, uploaded names
replace `/` with `__`. The checksum file keeps the original relative paths.

Requirements:

- GitHub CLI (`gh`) installed and authenticated with `gh auth login`.
- Root permissions for the debootstrap build.
- Build dependencies described in [`BUILD.md`](BUILD.md).
