#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
VERSION=${1:-}

usage() {
  echo "Usage: ./release.sh <version>" >&2
  echo "Example: ./release.sh 0.1.0" >&2
}

[[ -n "$VERSION" ]] || { usage; exit 2; }
VERSION=${VERSION#PaiOS-v}
VERSION=${VERSION#v}
CHANGELOG="$ROOT/CHANGELOG/$VERSION.md"
[[ -f "$CHANGELOG" ]] || { echo "missing changelog: $CHANGELOG" >&2; exit 1; }
command -v gh >/dev/null || { echo "GitHub CLI is required: https://cli.github.com/" >&2; exit 1; }
gh auth status >/dev/null || { echo "run 'gh auth login' first" >&2; exit 1; }

cd "$ROOT"
./script/build-all.sh
sudo ./script/build-pi4.sh

mapfile -t FILES < <(find build/Desktop build/Server -type f \( -name '*.img' -o -name '*.iso' \) -printf '%P\n' | sort)
[[ ${#FILES[@]} -gt 0 ]] || { echo "no files found under build/" >&2; exit 1; }

for profile in Desktop Server; do
  for arch in amd64 arm64 armhf; do
    for extension in img iso; do
      artifact="$profile/PaiOS-$arch/PaiOS-$arch.$extension"
      [[ -f "$ROOT/build/$artifact" ]] || {
        echo "missing release artifact: build/$artifact" >&2
        exit 1
      }
    done
  done
done
[[ -f "$ROOT/build/Server/PaiOS-rpi4/PaiOS-rpi4.img" ]] || {
  echo "missing release artifact: build/Server/PaiOS-rpi4/PaiOS-rpi4.img" >&2
  exit 1
}
[[ ${#FILES[@]} -eq 13 ]] || {
  echo "expected 13 release images, found ${#FILES[@]}" >&2
  exit 1
}

ASSET_DIR=$(mktemp -d "${TMPDIR:-/tmp}/paios-release.XXXXXX")
trap 'rm -rf -- "$ASSET_DIR"' EXIT
(cd build && sha256sum "${FILES[@]}") > "$ASSET_DIR/SHA256SUMS"
NOTES_FILE="$ASSET_DIR/release-notes.md"
cat "$CHANGELOG" > "$NOTES_FILE"
cat >> "$NOTES_FILE" <<'EOF'

Large image files are split into numbered `.partNNN` release assets to stay
below GitHub's per-file asset limit. Join each set of parts in numeric order
to reconstruct the original image, then verify it with `SHA256SUMS`.
EOF

TAG="PaiOS-v$VERSION"
gh release create "$TAG" \
  --verify-tag \
  --draft \
  --title "PaiOS $VERSION" \
  --notes-file "$NOTES_FILE"
gh release upload "$TAG" "$ASSET_DIR/SHA256SUMS#SHA256SUMS"

MAX_ASSET_BYTES=$((2 * 1024 * 1024 * 1024 - 1))
CHUNK_BYTES=$((1900 * 1024 * 1024))
for rel in "${FILES[@]}"; do
  source="$ROOT/build/$rel"
  asset=${rel//\//__}
  size=$(stat -c %s "$source")
  if (( size <= MAX_ASSET_BYTES )); then
    gh release upload "$TAG" "$source#$asset"
    continue
  fi

  prefix="$ASSET_DIR/$asset.part"
  split --bytes="$CHUNK_BYTES" --numeric-suffixes=0 --suffix-length=3 \
    "$source" "$prefix"
  for part in "$prefix"*; do
    gh release upload "$TAG" "$part"
  done
  rm -f -- "$prefix"*
done

gh release edit "$TAG" --draft=false

echo "Release created: $TAG"
