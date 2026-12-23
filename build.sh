#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PROFILE=${1:-}
TARGET=${2:-}
shift 2 || true

usage() {
  cat <<'EOF'
Usage: ./build.sh <desktop|server> <amd64|arm64|armhf> [--workdir DIR]

The first build slice uses live-build to produce a Debian 13 image.
Raspberry Pi 4 and 5 raw images use the arm64 profile and will be added by
the board image backend after the generic arm64 image is validated.
EOF
}

[[ -n "$PROFILE" && -n "$TARGET" ]] || { usage; exit 2; }
[[ "$PROFILE" == desktop || "$PROFILE" == server ]] || { echo "unknown profile: $PROFILE" >&2; usage; exit 2; }
case "$TARGET" in
  amd64|arm64|armhf) ;;
  *) echo "unsupported target: $TARGET" >&2; usage; exit 2 ;;
esac

command -v lb >/dev/null || { echo "live-build is required (install the Debian live-build package)" >&2; exit 1; }

WORKDIR="$ROOT/out/$PROFILE-$TARGET"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir) WORKDIR=${2:?missing directory after --workdir}; shift 2 ;;
    *) echo "unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

rm -rf "$WORKDIR"
mkdir -p "$WORKDIR"
cp -a "$ROOT/distro/live/common/." "$WORKDIR/"
cp -a "$ROOT/distro/live/$PROFILE/." "$WORKDIR/"

cd "$WORKDIR"
lb config \
  --distribution trixie \
  --architectures "$TARGET" \
  --binary-images iso-hybrid \
  --debian-installer live \
  --archive-areas "main contrib non-free-firmware" \
  --image-name "paios-$PROFILE-$TARGET"
lb build

echo "Image output: $WORKDIR/live-image-$TARGET.hybrid.iso"
