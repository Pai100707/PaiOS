# Universal image

โครงสร้าง (GPT): พาร์ทิชัน 1 = ESP FAT32 (เริ่ม LBA 2048), พาร์ทิชัน 2 = BIOS boot (LBA 34-2047, เก็บ stage2)
MBR ป้องกัน (protective MBR) มี stage1 ของ BIOS

ใน ESP:
- `EFI/BOOT/BOOTX64.EFI, BOOTIA32.EFI, BOOTAA64.EFI, BOOTARM.EFI, BOOTRISCV64.EFI` (firmware เลือกตัวที่ตรงกับ CPU)
- `PAIBOOT/paiboot.toml`
- ไฟล์ Raspberry Pi 4 ที่ราก (start4.elf, fixup4.dat, dtb, config.txt, RPI_EFI.fd, overlays, firmware/) จาก
  https://github.com/pftf/RPi4 v1.54-rc (sha256 ของ zip: 33243ecc0120a071eb57c4242570dbcdb38b020344f96189bd67cdef394e6057)
  ไลเซนส์ของ firmware อยู่ใน `firmware/LICENCE.txt` ในไฟล์ image และ third_party/rpi4

ข้อจำกัดที่ต้องรู้
- Pi 4: ขั้นตอนบูตคือ ROM → start4.elf → RPI_EFI.fd (EDK2) → BOOTAA64.EFI ยังไม่ได้ทดสอบบนบอร์ดจริง และต้องอัปเดต EEPROM ของ Pi 4 ให้รองรับบูตจาก USB/SD ตามต้องการ
- Pi 5 และ Pi 3 ใช้ firmware คนละชุด ยังไม่รวม
- Secure Boot ไม่รองรับ: ต้องปิด Secure Boot ถ้า firmware บังคับตรวจลายเซ็น
- BIOS: เห็นเฉพาะดิสก์ตัวอื่นที่ BIOS เปิดให้ (INT 13h) และ chainload ได้เฉพาะ boot sector ที่มี 0xAA55
- บางเมนบอร์ดบูต GPT ผ่าน BIOS ไม่ได้ถ้า BIOS ต้องการ MBR แบบ active ยังไม่ได้ทดสอบกับเครื่องจริง
