/* Stage 2 entry at 0x8000: set up segments, clear bss, call C. */
.code16gcc
.section .text.start
.global _start
_start:
  cli
  xorw %ax, %ax
  movw %ax, %ds
  movw %ax, %es
  movw %ax, %ss
  movw $0x7000, %sp
  sti
  movb %dl, %bl
  movl $__bss_start, %edi
  movl $__bss_end, %ecx
  subl %edi, %ecx
  xorb %al, %al
  rep stosb
  movzbl %bl, %edx
  pushl %edx
  calll bios_main
1: hlt
  jmp 1b
