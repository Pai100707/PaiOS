#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
VERSION=${1:-}

usage() {
  echo "Usage: ./release.sh <version>" >&2
  echo "Example: ./release.sh 0.1.0" >&2
}

[[ -n "$VERSION" ]] || { usage; exit 2; }
VERSION=${VERSION#v}
CHANGELOG="$ROOT/CHANGELOG/$VERSION.md"
[[ -f "$CHANGELOG" ]] || { echo "missing changelog: $CHANGELOG" >&2; exit 1; }
command -v gh >/dev/null || { echo "GitHub CLI is required: https://cli.github.com/" >&2; exit 1; }
gh auth status >/dev/null || { echo "run 'gh auth login' first" >&2; exit 1; }

cd "$ROOT"
./script/build-all.sh

mapfile -t FILES < <(find build -type f ! -name SHA256SUMS -printf '%P\n' | sort)
[[ ${#FILES[@]} -gt 0 ]] || { echo "no files found under build/" >&2; exit 1; }

(cd build && sha256sum "${FILES[@]}") > build/SHA256SUMS

ASSET_DIR="$ROOT/.release-assets"
rm -rf "$ASSET_DIR"
mkdir -p "$ASSET_DIR"
for rel in "${FILES[@]}"; do
  safe=${rel//\//__}
  cp "build/$rel" "$ASSET_DIR/$safe"
done
cp build/SHA256SUMS "$ASSET_DIR/SHA256SUMS"

TAG="v$VERSION"
gh release create "$TAG" \
  --target main \
  --title "PaiOS $VERSION" \
  --notes-file "$CHANGELOG" \
  "$ASSET_DIR"/*

echo "Release created: $TAG"
