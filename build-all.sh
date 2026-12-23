#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

cleanup_wget_logs() {
  find "$ROOT" -type f \( -name 'wget-log' -o -name 'wget-log.[0-9]*' \) -delete 2>/dev/null || true
}
trap cleanup_wget_logs EXIT

sudo -v
failed=0

for profile in desktop server; do
  for arch in amd64 arm64 armhf; do
    case "$profile" in
      desktop) label=Desktop ;;
      server) label=Server ;;
    esac
    artifact_name="PaiOS-$arch"
    log_dir="$ROOT/logs/$label/$artifact_name"
    log_file="$log_dir/$artifact_name.log"
    mkdir -p "$log_dir"
    : > "$log_file"
    printf 'PaiOS build: %s %s\nStarted: %s\n\n' "$label" "$arch" "$(date -u +%FT%TZ)" | tee -a "$log_file"

    set +e
    sudo ./build.sh "$profile" "$arch" 2>&1 | tee -a "$log_file"
    status=${PIPESTATUS[0]}
    set -e

    printf '\nFinished: %s\nExit code: %s\n' "$(date -u +%FT%TZ)" "$status" | tee -a "$log_file"
    if (( status != 0 )); then
      failed=1
      printf 'Build failed: %s %s\n' "$label" "$arch" | tee -a "$log_file"
    fi
  done
done

exit "$failed"
