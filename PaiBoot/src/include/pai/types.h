/* Basic freestanding types shared by all modules. */
#ifndef PAI_TYPES_H
#define PAI_TYPES_H
typedef unsigned char u8; typedef unsigned short u16;
typedef unsigned int u32; typedef unsigned long long u64;
typedef signed int i32;
#if defined(PAI_ARCH_IA32) || defined(PAI_ARCH_ARM32)
typedef u32 usize;
#else
typedef u64 usize;
#endif
#define NULL ((void *)0)
#define PAI_VERSION "1.0.0-dev"
#if defined(PAI_ARCH_X86_64)
#define PAI_ARCH_NAME "x86_64"
#define PAI_PE_MACHINE 0x8664
#elif defined(PAI_ARCH_ARM64)
#define PAI_ARCH_NAME "arm64"
#define PAI_PE_MACHINE 0xAA64
#elif defined(PAI_ARCH_IA32)
#define PAI_ARCH_NAME "ia32"
#define PAI_PE_MACHINE 0x014C
#elif defined(PAI_ARCH_ARM32)
#define PAI_ARCH_NAME "arm32"
#define PAI_PE_MACHINE 0x01C2
#elif defined(PAI_ARCH_RISCV64)
#define PAI_ARCH_NAME "riscv64"
#define PAI_PE_MACHINE 0x5064
#else
#error "unsupported architecture"
#endif
#if defined(PAI_ARCH_IA32) || defined(PAI_ARCH_ARM32)
#define PAI_PE_MAGIC 0x10B
#else
#define PAI_PE_MAGIC 0x20B
#endif
#endif
