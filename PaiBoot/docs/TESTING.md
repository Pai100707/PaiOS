# Test results

รันด้วย `tests/uefi_x86_64.sh` และ `tests/uefi_arm64.sh` (ภาพผลลัพธ์อยู่ใน `tests/results/`)
ดิสก์ทดสอบสร้างโดย `tests/mk_fake_os_disk.sh`: ESP ปลอมที่ใช้สำเนาไบนารีของ PaiBoot เองแทน Windows/Ubuntu/Fedora/systemd/UKI และมีไฟล์ขยะ `evil.efi`

| ข้อ | x86_64 OVMF | arm64 AAVMF |
|---|---|---|
| บูตจาก raw GPT image | ผ่าน | ผ่าน |
| ตรวจพบ Windows/Shim/GRUB/systemd-boot/UKI/Fallback | ผ่าน | ผ่าน |
| ปฏิเสธไฟล์ที่ไม่ใช่ PE (evil.efi) | ผ่าน | ผ่าน |
| shim ซ่อน grub ของ ubuntu | ผ่าน | ผ่าน |
| ไม่แสดง fallback ของ volume ที่บูต | ผ่าน | ผ่าน |
| Arrow keys / Enter / D (set default) | ผ่าน | ผ่าน (arrow, Enter) |
| Countdown แล้วบูต default อัตโนมัติ | ผ่าน | ผ่าน |
| Chainload (ไบนารีลูกขึ้นมาจาก volume ที่ถูกเลือก) | ผ่าน | ผ่าน |
| Save config / Boot Manager toggle / Rescan | ยังไม่ได้ทดสอบอัตโนมัติ | ยังไม่ได้ทดสอบ |

ข้อสังเกต: arm64 ต้องเรียก ConnectController กับทุก handle ก่อนจึงเห็นดิสก์ตัวที่สอง (แก้แล้ว)

## BIOS / ISO (`tests/bios_x86_64.sh`, `tests/iso_x86_64.sh`)

ดิสก์ทดสอบ BIOS สร้างโดย `tests/mk_fake_bios_disk.sh` (MBR + พาร์ทิชัน NTFS ปลอมที่ boot sector พิมพ์ข้อความ)

| ข้อ | ผล |
|---|---|
| IMG บูตผ่าน SeaBIOS (stage1 ใน MBR, stage2 ใน BIOS boot partition) | ผ่าน |
| ตรวจพบพาร์ทิชัน NTFS บนดิสก์ตัวที่สอง และไม่แสดงดิสก์ที่บูตมา | ผ่าน |
| Enter แล้ว chainload boot sector | ผ่าน |
| Countdown แล้วบูตรายการแรกอัตโนมัติ | ผ่าน |
| ISO บูตผ่าน SeaBIOS (El Torito no-emulation) แล้ว chainload | ผ่าน |
| ISO บูตผ่าน OVMF (UEFI) | ผ่าน (ไม่มี OS อื่นในเครื่องจึงเห็นแค่เมนูเปล่า) |
| ISO arm64 | ยังไม่ได้ทดสอบ |
| ฮาร์ดแวร์จริง | ยังไม่ได้ทดสอบเลย |

ข้อจำกัด BIOS: ไม่มีไฟล์ config และ Settings, เลือกได้แค่ boot sector ที่มี 0xAA55, การ chainload Windows จากดิสก์ลำดับที่ไม่ใช่ตัวแรกอาจต้องสลับหมายเลขไดรฟ์ (ยังไม่ทำ), ISO เขียนลง USB ให้ใช้ IMG แทน

## ช่วงที่ 4 (`tests/uefi_x86_64_config.sh`, `tests/uefi_x86_64_linux.sh`, `tests/iso_arm64.sh`)

| ข้อ | ผล |
|---|---|
| Boot Manager สลับ enable/disable แล้ว Save: ไฟล์ `paiboot.toml` ถูกเขียนจริง (timeout = 8, disabled = [...]) | ผ่าน (x86_64 OVMF) |
| ตรวจ BLS entry, vmlinuz+initramfs, ข้าม initramfs fallback | ผ่าน (x86_64 OVMF) |
| ส่ง `initrd=... options` ผ่าน LoadOptions ไปยัง image ที่ถูกโหลด | ผ่าน (ยืนยันด้วยไบนารีลูกที่แสดง options) |
| ISO arm64 บูตจาก CD-ROM | ผ่าน (AAVMF) |
| Rescan เป็นปุ่มเมนู ทดสอบทางอ้อมผ่านการสแกนตอนเริ่ม | ยังไม่ได้ทดสอบแยก |
| บูต Linux kernel จริง | ยังไม่ได้ทดสอบ (ใช้ไบนารีปลอม) |

## ช่วงที่ 5: `tests/run_all.sh` (ผลล่าสุด)

ทดสอบอัตโนมัติด้วย serial/VGA text dump (ไม่ใช่แค่ภาพหน้าจอ) universal image ถูกบูตภายใต้ BIOS, OVMF x64, OVMF32, AAVMF, AAVMF32 และ RISC-V EDK2

# Test summary (run 2026-12-20)

| test | result | detail |
|---|---|---|
| config_save_boot_manager | PASS | paiboot.toml written with timeout and disabled entry |
| iso_bios | PASS | text screen contains: x86 BIOS NTFS |
| iso_uefi_arm64 | PASS | serial output contains: (arm64) |
| iso_uefi_x64 | PASS | serial output contains: (x86_64) |
| uni_arm32 | PASS | serial output contains: (arm32) |
| uni_arm64 | PASS | serial output contains: (arm64) |
| uni_bios | PASS | text screen contains: x86 BIOS NTFS |
| uni_ia32 | PASS | serial output contains: (ia32) |
| uni_riscv64 | PASS | serial output contains: (riscv64) |
| uni_x64 | PASS | serial output contains: (x86_64) Windows Boot Manager Shim (Linux) (ubuntu) GRUB (fedora) systemd-boot (systemd) |

ที่ยังไม่ได้ทดสอบ: Raspberry Pi 4 จริง, ฮาร์ดแวร์จริงทุกแบบ, สแกน/chainload บน ia32/arm32/riscv64, บูต Linux kernel จริง, Secure Boot

## ช่วงที่ 6: ทดสอบเพิ่ม (`tests/run_all.sh --extra`, รันแยกได้)

| ข้อ | ผล |
|---|---|
| สแกนบน ia32, arm32, riscv64 (Windows/Shim/GRUB/systemd-boot/UKI ตรวจพบ, ไฟล์ที่ไม่ใช่ PE ถูกปฏิเสธ) | ผ่าน ทั้ง 3 |
| Chainload บน ia32, arm32, riscv64 (ส่ง Enter ผ่าน serial แล้วไบนารีลูกขึ้นเมนู) | ผ่าน ทั้ง 3 |
| บูต Linux kernel จริง (Ubuntu 6.8.0-155 EFI stub) ผ่าน BLS entry ใน OVMF: kernel รับ command line จาก PaiBoot ตรงตัว | ผ่าน |

ข้อสังเกต: การทดสอบ kernel ไม่มี rootfs/initrd (kernel จะ panic ที่ mount root ซึ่งคาดไว้) เพื่อพิสูจน์การโหลด kernel และส่ง options เท่านั้น ยังไม่ได้ทดสอบ initrd= จริงกับ kernel
