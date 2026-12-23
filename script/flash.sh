#!/usr/bin/env python3
"""Flash a PaiOS image to a whole block device after explicit confirmation."""

import os
import shutil
import subprocess
import sys
from pathlib import Path


def run(command, *, capture=False):
    return subprocess.run(command, check=True, text=True, capture_output=capture)


def fail(message):
    print(f"Error: {message}", file=sys.stderr)
    raise SystemExit(1)


if os.geteuid() != 0:
    fail("run with sudo: sudo ./script/flash.sh [image]")

if any(shutil.which(command) is None for command in ("lsblk", "findmnt", "dd", "wipefs")):
    fail("lsblk, findmnt, dd, and wipefs are required")

image_text = sys.argv[1] if len(sys.argv) > 1 else input("Image path: ").strip()
image = Path(image_text).expanduser().resolve()
if not image.is_file():
    fail(f"image not found: {image}")

disk_text = input("/dev/").strip()
if not disk_text:
    fail("no disk selected")
disk = Path(disk_text if disk_text.startswith("/dev/") else f"/dev/{disk_text}").resolve()
if not disk.exists():
    fail(f"device not found: {disk}")

device_type = subprocess.check_output(["lsblk", "-ndo", "TYPE", str(disk)], text=True).strip()
if device_type != "disk":
    fail(f"{disk} is not a whole disk (detected type: {device_type or 'unknown'})")

model = subprocess.check_output(
    ["lsblk", "-ndo", "MODEL", str(disk)], text=True
).strip() or "unknown model"
size = subprocess.check_output(["lsblk", "-ndo", "SIZE", str(disk)], text=True).strip()
children = subprocess.check_output(
    ["lsblk", "-lnpo", "NAME,TYPE", str(disk)], text=True
).splitlines()
partitions = [line.split()[0] for line in children[1:] if len(line.split()) > 1 and line.split()[1] == "part"]

print()
print("WARNING: this permanently erases the selected disk.")
print(f"Image: {image} ({image.stat().st_size} bytes)")
print(f"Disk:  {disk} ({size}, {model})")
print("All partitions on this disk will be unmounted and overwritten.")
if input("Type y to continue, or anything else to cancel: ").strip().lower() != "y":
    print("Cancelled.")
    raise SystemExit(0)

for partition in reversed(partitions):
    mounted = subprocess.run(
        ["findmnt", "--noheadings", "--source", partition, "--output", "TARGET"],
        text=True,
        capture_output=True,
    )
    if mounted.returncode not in (0, 1):
        fail(f"could not check mount state for {partition}: {mounted.stderr.strip()}")
    if mounted.returncode == 0:
        result = subprocess.run(["umount", partition], text=True, capture_output=True)
        if result.returncode != 0:
            fail(f"could not unmount {partition}: {result.stderr.strip()}")
        mounted = subprocess.run(
            ["findmnt", "--noheadings", "--source", partition, "--output", "TARGET"],
            text=True,
            capture_output=True,
        )
        if mounted.returncode == 0:
            fail(f"{partition} is still mounted at {mounted.stdout.strip()}")
        if mounted.returncode != 1:
            fail(f"could not verify unmount of {partition}: {mounted.stderr.strip()}")

run(["wipefs", "--all", "--force", str(disk)])
run([
    "dd",
    f"if={image}",
    f"of={disk}",
    "bs=16M",
    "conv=fsync",
    "status=progress",
])
run(["sync"])
print(f"Flash complete: {image} -> {disk}")
