/* Stage 1 for hard disks: loads stage 2 from LBA STAGE2_LBA via INT 13h extensions. */
.code16
.section .text
.global _start
_start:
  cli
  xorw %ax, %ax
  movw %ax, %ds
  movw %ax, %es
  movw %ax, %ss
  movw $0x7C00, %sp
  sti
  movb %dl, boot_drive
  movw $dap, %si
  movb $0x42, %ah
  int $0x13
  jc fail
  movb boot_drive, %dl
  ljmp $0, $0x8000
fail:
  movw $0x0E45, %ax          /* print 'E' */
  int $0x10
1: hlt
  jmp 1b
boot_drive: .byte 0
.balign 4
dap:
  .byte 0x10, 0
  .word STAGE2_SECTORS
  .word 0x8000, 0
  .long STAGE2_LBA, 0
