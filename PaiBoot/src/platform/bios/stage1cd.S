/* Stage 1 for El Torito (no emulation): relocates the loaded image to 0x8000. */
.code16
.section .text
.global _start
_start:
  cli
  xorw %ax, %ax
  movw %ax, %ds
  movw %ax, %es
  movw %ax, %ss
  movw $0x7000, %sp
  sti
  std
  movw $(0x7E00 + STAGE2_SIZE - 2), %si
  movw $(0x8000 + STAGE2_SIZE - 2), %di
  movw $(STAGE2_SIZE / 2), %cx
  rep movsw
  cld
  ljmp $0, $0x8000
