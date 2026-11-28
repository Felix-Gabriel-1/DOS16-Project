.code16
.section .text
.global boot_start

boot_start:
    .byte 0xEB, 0x3C, 0x90
    .ascii "MINISOD "
    .word 512
    .byte 1
    .word 8
    .byte 2
    .word 224
    .word 2880
    .byte 0xF0
    .word 9
    .word 18
    .word 2
    .long 0
    .long 0
    .byte 0
    .byte 0
    .byte 0x29
    .long 0x4D534F31
    .ascii "MINISO DOS "
    .ascii "FAT12   "

boot_normalized:
    cli
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0x7C00, %sp
    sti
    movb %dl, boot_drive

    movw $0xC200, %bx
    movw $0x0002, %cx
    xorw %dx, %dx
    movb boot_drive, %dl
    movb $0x02, %ah
    movb $7, %al
    int $0x13
    jc boot_disk_error

    movb boot_drive, %dl
    ljmp $0x0000, $0xC200

boot_disk_error:
    movw $boot_error, %si
boot_error_next:
    lodsb
    testb %al, %al
    jz boot_halt
    movb $0x0E, %ah
    movb $0, %bh
    int $0x10
    jmp boot_error_next

boot_halt:
    cli
1:
    hlt
    jmp 1b

boot_drive:
    .byte 0
boot_error:
    .asciz "MiniSO-DOS: disk read error"

.org 510
.word 0xAA55
