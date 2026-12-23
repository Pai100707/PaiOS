# Architecture

    src/include/pai/   types, str, platform.h (interface), core.h (data structures)
    src/core/          config (TOML subset), pe (image validation), scan, boot, tui, main
    src/platform/uefi/ efi.h, platform.c (implements platform.h), entry.c

หลักการ
- core ไม่รู้จัก firmware ทุกอย่างผ่าน `platform.h` เพิ่ม BIOS/Raspberry Pi ได้โดยเพิ่ม backend ใหม่
- สแกนแบบ read-only ใช้เฉพาะ Simple File System ของ firmware (FAT บน ESP เป็นหลัก) ext4/NTFS/btrfs ต้องเขียน driver แยก
- ก่อน chainload ตรวจ PE: MZ, PE signature, machine ตรงกับ CPU, PE32+, subsystem = EFI application ไฟล์ที่ไม่ผ่านจะไม่ถูกแสดงและไม่ถูกรัน
- chainload สร้าง device path ของไฟล์แล้วให้ firmware LoadImage เอง ทำให้ Secure Boot ของ firmware ตรวจได้ (ถ้าเปิดอยู่)
- ตัวกรอง: shim ซ่อน grub ใน directory เดียวกัน, ไม่แสดงตัวเองซ้ำใน volume ที่บูตมา

## BIOS (src/platform/bios)
- stage1.S: โค้ดใน MBR (440 ไบต์) โหลด stage2 จาก LBA 34 (BIOS boot partition บน GPT) ด้วย INT 13h extensions
- stage1cd.S: boot image ของ El Torito ย้าย stage2 ไป 0x8000
- main.c: stage2 แบบ 16-bit (gcc -m16) ขนาด ~3.5 KB: สแกน MBR/VBR แบบ read-only, เมนู, chainload ไปที่ 0x7C00
- BIOS backend ยังไม่ได้ใช้ core/ ร่วมกับ UEFI (core ผูกกับ EFI path) งานถัดไปคือทำให้ core คอมไพล์เป็น 16-bit ได้หรือใช้ stage2 แบบ 32-bit

## 32-bit และ RISC-V
- `usize` เป็น 32-bit บน ia32/arm32; ไม่ใช้การหาร 64-bit หรือหารทั่วไปในโค้ดเพื่อไม่ต้องพึ่ง runtime library
- อ่านค่า 64-bit จาก buffer ผ่าน memcpy เพื่อเลี่ยง unaligned access (ARM32 LDRD, RISC-V)
- RISC-V: PE มี section เดียวสิทธิ์ RWX และไม่มี .reloc; entry.c ประมวลผล R_RISCV_RELATIVE จาก ELF header ที่อยู่ในอิมเมจ
