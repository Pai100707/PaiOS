# Roadmap
เสร็จแล้ว: UEFI x86_64/ia32/arm64/arm32/riscv64, BIOS chainload, ISO, universal image, Linux/BLS, config save
ต่อไป (เรียงตามความสำคัญ)
1. ทดสอบบนฮาร์ดแวร์จริง (PC UEFI/BIOS, Pi 4)
2. ทดสอบ initrd= กับ rootfs จริง และ Linux entry บน arch อื่นนอกจาก x86_64
3. Pi 5 / Pi 3 firmware, i386 BIOS แบบ 32-bit ที่ใช้ core ร่วมกับ UEFI
4. Driver read-only สำหรับ ext4/NTFS, Secure Boot (shim/MOK), reproducible build, Boot order ใน config
