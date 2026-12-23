# PaiBoot (1.0.0-dev)

Bootloader ของ Pai100707 เขียนด้วย C (freestanding) แยกชั้น core / platform ชัดเจน

## ไฟล์เดียวบูตได้ทุกแพลตฟอร์ม

`PaiBoot-1.0.0-dev-universal.img` (128 MiB, GPT) เขียนลง USB/SD เครื่องเดียวบูตได้บน:
BIOS x86, UEFI x86_64 / ia32 / arm64 / arm32 / riscv64 และ Raspberry Pi 4 (ดูข้อจำกัด)

    sudo dd if=build/PaiBoot-1.0.0-dev-universal.img of=/dev/sdX bs=4M conv=fsync status=progress

ระวัง: `dd` ลบข้อมูลทั้งอุปกรณ์ ตรวจชื่ออุปกรณ์ให้ถูกก่อนเสมอ

## สถานะจริง

| เป้าหมาย | สถานะ | ทดสอบด้วย |
|---|---|---|
| UEFI x86_64 | ครบ: TUI, สแกน, chainload, config, บูต Linux kernel จริงผ่าน BLS (ทดสอบแล้ว) | QEMU q35 + OVMF |
| UEFI arm64 | ครบเท่า x86_64 | QEMU virt + AAVMF |
| UEFI ia32 | ครบเท่า x86_64 ยกเว้นยังไม่ทดสอบ Linux entry | QEMU + OVMF32 |
| UEFI arm32 | สแกน + chainload ผ่าน (ยังไม่ทดสอบ Linux entry) | QEMU virt Cortex-A15 + AAVMF32 |
| UEFI riscv64 | สแกน + chainload ผ่าน (ยังไม่ทดสอบ Linux entry) | QEMU virt + EDK2 |
| Legacy BIOS x86 | แบบจำกัด: เมนู, สแกน MBR, chainload boot sector, countdown (ไม่มี config/FS driver/kernel) | QEMU + SeaBIOS |
| Raspberry Pi 4 | ใส่ firmware UEFI (pftf/RPi4 v1.54-rc) + PaiBoot arm64 ไว้ใน image แล้ว **ยังไม่ได้ทดสอบ** (ไม่มี emulator) | - |
| Raspberry Pi 3 / 5 / Zero / รุ่นเก่า | ไม่รองรับ | - |
| ISO x86_64 (BIOS+UEFI), ISO arm64 (UEFI) | บูตได้ | SeaBIOS, OVMF, AAVMF |
| ISO ia32 / arm32 / riscv64 | ไม่มี (ใช้ IMG แทน) | - |

ผลทดสอบละเอียดใน docs/TESTING.md ยังไม่เคยทดสอบบนฮาร์ดแวร์จริง

## Build และทดสอบ

    ./build.sh --universal --img --iso   # ทุกอย่าง
    ./build.sh --arch arm32              # เฉพาะ arch
    tests/run_all.sh                     # ทดสอบหลักใน QEMU (ประมาณ 2 นาที)
    tests/run_all.sh --extra             # รวมสแกน/chainload ทุก arch และบูต Linux จริง (ช้า ต้องมีอินเทอร์เน็ตเพื่อดึง kernel)

รายละเอียด: docs/BUILD.md, docs/ARCHITECTURE.md, docs/UNIVERSAL.md

## Config

`\PAIBOOT\paiboot.toml` บน ESP ที่บูตมา (ตัวอย่างใน config/paiboot.toml)
รองรับ: timeout, default, rescan_on_startup, console_max (ใช้โหมดข้อความที่ใหญ่ที่สุดของ firmware, ปิดได้ใน Settings), kernel_options, disabled = [...], [[entry]] (name, path, initrd, options, enabled)
Settings เขียนไฟล์เมื่อผู้ใช้เลือก Save เท่านั้น การสแกนดิสก์เป็น read-only เสมอ

Linux: ตรวจ `\boot\vmlinuz*` + initramfs และ `\loader\entries\*.conf` (BLS) บน volume FAT; kernel ต้องมี EFI stub
ใส่ `root=` ผ่าน kernel_options หรือ options ของ entry

หน้าจอ: UEFI ใช้โหมดข้อความที่ใหญ่ที่สุดที่ firmware เปิดให้ (ขนาดจริงขึ้นกับ firmware); BIOS ใช้ 80x25 ตายตัว; ยังไม่มีโหมดกราฟิกเต็มจอ
