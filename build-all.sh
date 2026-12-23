#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

sudo -v

for profile in desktop server; do
  for arch in amd64 arm64 armhf; do
    sudo ./build.sh "$profile" "$arch"
  done
done
