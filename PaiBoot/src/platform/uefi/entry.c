/* UEFI image entry point. */
#include "efi.h"

void plat_uefi_init(EFI_HANDLE image, EFI_SYSTEM_TABLE *st);
void pai_main(void);

#if defined(PAI_ARCH_RISCV64)
/* The PE wrapper carries no relocation table, so apply the ELF RELATIVE relocations here. */
extern char __ehdr_start[] __attribute__((visibility("hidden")));
#define LINK_BASE 0x1000ULL

static u64 rd(const u8 *p, int n) { u64 v = 0; while (n--) v = (v << 8) | p[n]; return v; }

static void relocate_self(void) {
  const u8 *eh = (const u8 *)__ehdr_start;
  u64 bias = (u64)(usize)eh - LINK_BASE;
  u64 phoff = rd(eh + 32, 8); u32 phnum = (u32)rd(eh + 56, 2), phsz = (u32)rd(eh + 54, 2);
  for (u32 i = 0; i < phnum; i++) {
    const u8 *ph = eh + phoff + (u64)i * phsz;
    if (rd(ph, 4) != 2) continue; /* PT_DYNAMIC */
    const u8 *dyn = (const u8 *)(usize)(bias + rd(ph + 16, 8));
    u64 rela = 0, relasz = 0;
    for (; rd(dyn, 8) != 0; dyn += 16) {
      if (rd(dyn, 8) == 7) rela = rd(dyn + 8, 8);
      if (rd(dyn, 8) == 8) relasz = rd(dyn + 8, 8);
    }
    for (u64 off = 0; off + 24 <= relasz; off += 24) {
      const u8 *r = (const u8 *)(usize)(bias + rela + off);
      if ((rd(r + 8, 8) & 0xFFFFFFFF) != 3) continue; /* R_RISCV_RELATIVE */
      u8 *target = (u8 *)(usize)(bias + rd(r, 8));
      u64 val = bias + rd(r + 16, 8);
      for (int b = 0; b < 8; b++) target[b] = (u8)(val >> (8 * b));
    }
  }
}
#endif

#ifdef PAI_DEBUG_PL011
/* Debug aid for QEMU virt: raw character output on the PL011 UART. */
static void dbg(char c) { *(volatile u32 *)0x09000000 = (u32)c; }
#else
#define dbg(c) ((void)0)
#endif

EFI_STATUS EFIAPI efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *st) {
#if defined(PAI_ARCH_RISCV64)
  relocate_self();
#endif
  dbg('S');
  plat_uefi_init(image, st);
  dbg('I');
  pai_main();
  dbg('M');
  return EFI_SUCCESS;
}
