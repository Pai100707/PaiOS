#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

sudo -v
failed=0

for profile in desktop server; do
  for arch in amd64 arm64 armhf; do
    set +e
    sudo ./script/build.sh "$profile" "$arch"
    status=$?
    set -e

    if (( status != 0 )); then
      failed=1
      printf 'Build failed: %s %s\n' "$profile" "$arch"
    fi
  done
done

exit "$failed"
