
# .COM startup compatible with GCC's -m16 calling convention.
.code16gcc
.section .text.startup
.global _start
.extern main
.extern __bss_start
.extern __bss_size

_start:
    movw %cs, %ax
    movw %ax, %ds
    movw %ax, %es
    movw $__bss_start, %di
    movw $__bss_size, %cx
    xorw %ax, %ax
    cld
    rep stosb
    call main
    movb $0x4C, %ah
    int $0x21
