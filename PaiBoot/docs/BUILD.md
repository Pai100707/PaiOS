# Build

CachyOS/Arch: `sudo pacman -S clang lld llvm gcc binutils mtools gptfdisk dosfstools xorriso python qemu-full edk2-ovmf edk2-aarch64 edk2-arm edk2-riscv64`
(ชื่อแพ็กเกจ firmware อาจต่างกัน และพาธใน tests/run_all.sh ต้องแก้ให้ตรงกับเครื่อง)

    ./build.sh [--arch x86_64|ia32|arm64|arm32|riscv64]... [--all] [--img] [--iso] [--universal] [--clean]

- x86_64/ia32/arm64/arm32: clang + lld-link เป็น PE/COFF ตรงๆ (ไม่ใช้ gnu-efi); arm32 ถูก patch machine เป็น 0x01C2 ด้วย scripts/pe_set_machine.py
- riscv64: LLVM ไม่มี PE target จึง link เป็น PIE ELF แล้ว scripts/elf2pe.py ห่อเป็น PE32+ และ entry.c ทำ self-relocation
- BIOS: gcc -m16 + as/ld (scripts/build_bios.sh)
- debug บน QEMU virt: `PAI_EXTRA_CFLAGS=-DPAI_DEBUG_PL011 ./build.sh --arch arm32`
- arm32 ห้ามใช้ NEON/VFP (firmware ไม่เปิดให้) จึงมี -mno-implicit-float -mfpu=none
