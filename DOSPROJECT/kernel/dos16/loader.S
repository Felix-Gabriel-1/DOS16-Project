.code16
.section .text
.global loader_entry

.set ROOT_BUFFER, 0x3000
.set FAT_BUFFER, 0x4C00
.set FAT_FIRST_SECTOR, 8
.set FAT_SECTOR_COUNT, 9
.set ROOT_FIRST_SECTOR, 26
.set ROOT_SECTOR_COUNT, 14
.set DATA_FIRST_SECTOR, 40
.set KERNEL_LOAD_ADDRESS, 0x7E00
.set KERNEL_MAX_SIZE, 0x4000

loader_entry:
    cli
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0xC000, %sp
    movb %dl, %cs:boot_drive
    sti

    call load_fat
    jc loader_disk_error
    call load_root
    jc loader_disk_error
    call find_kernel
    jc loader_kernel_missing

    cmpw $0, 30(%si)
    jne loader_kernel_invalid
    movw 28(%si), %ax
    testw %ax, %ax
    jz loader_kernel_invalid
    cmpw $KERNEL_MAX_SIZE, %ax
    ja loader_kernel_invalid
    movw %ax, kernel_size
    movw 26(%si), %ax
    movw %ax, kernel_cluster
    movw kernel_size, %ax
    addw $511, %ax
    shrw $9, %ax
    movw %ax, kernel_sectors_left
    movw $KERNEL_LOAD_ADDRESS, kernel_load_offset

loader_read_kernel:
    cmpw $0, kernel_sectors_left
    je loader_verify_kernel_chain
    cmpw $2, kernel_cluster
    jb loader_kernel_invalid
    cmpw $2842, kernel_cluster
    jae loader_kernel_invalid
    movw kernel_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    xorw %dx, %dx
    movw %dx, %es
    movw kernel_load_offset, %bx
    call disk_read_sector
    jc loader_disk_error
    addw $512, kernel_load_offset
    decw kernel_sectors_left
    je loader_verify_kernel_chain

    call fat_next_cluster
    cmpw $2, %ax
    jb loader_kernel_invalid
    cmpw $2842, %ax
    jae loader_kernel_invalid
    movw %ax, kernel_cluster
    jmp loader_read_kernel

loader_verify_kernel_chain:
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jb loader_kernel_invalid
    movb %cs:boot_drive, %dl
    ljmp $0x0000, $KERNEL_LOAD_ADDRESS

load_fat:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    movw $FAT_FIRST_SECTOR, %ax
    movw $FAT_BUFFER, %di
    movw $FAT_SECTOR_COUNT, %bp
load_fat_next:
    pushw %ax
    pushw %di
    pushw %bp
    xorw %dx, %dx
    movw %dx, %es
    movw %di, %bx
    call disk_read_sector
    jc load_fat_failed
    popw %bp
    popw %di
    popw %ax
    incw %ax
    addw $512, %di
    decw %bp
    jnz load_fat_next
    clc
    jmp load_fat_done
load_fat_failed:
    popw %bp
    popw %di
    popw %ax
    stc
load_fat_done:
    popw %bp
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

load_root:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    movw $ROOT_FIRST_SECTOR, %ax
    movw $ROOT_BUFFER, %di
    movw $ROOT_SECTOR_COUNT, %bp
load_root_next:
    pushw %ax
    pushw %di
    pushw %bp
    xorw %dx, %dx
    movw %dx, %es
    movw %di, %bx
    call disk_read_sector
    jc load_root_failed
    popw %bp
    popw %di
    popw %ax
    incw %ax
    addw $512, %di
    decw %bp
    jnz load_root_next
    clc
    jmp load_root_done
load_root_failed:
    popw %bp
    popw %di
    popw %ax
    stc
load_root_done:
    popw %bp
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

find_kernel:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %di
    movw $ROOT_BUFFER, %si
    movw $224, %cx
find_kernel_next:
    cmpb $0, (%si)
    je find_kernel_missing
    cmpb $0xE5, (%si)
    je find_kernel_skip
    movb 11(%si), %al
    testb $0x18, %al
    jnz find_kernel_skip
    pushw %si
    pushw %di
    pushw %cx
    movw $kernel_name, %di
    movw $11, %cx
    repe cmpsb
    popw %cx
    popw %di
    popw %si
    je find_kernel_found
find_kernel_skip:
    addw $32, %si
    loop find_kernel_next
find_kernel_missing:
    stc
    jmp find_kernel_done
find_kernel_found:
    clc
find_kernel_done:
    popw %di
    popw %cx
    popw %bx
    popw %ax
    ret

fat_next_cluster:
    pushw %bx
    pushw %dx
    movw kernel_cluster, %ax
    movw %ax, %bx
    movw %ax, %dx
    shrw $1, %bx
    addw %dx, %bx
    movw FAT_BUFFER(%bx), %ax
    testw $1, %dx
    jz fat_next_even
    shrw $4, %ax
    jmp fat_next_done
fat_next_even:
    andw $0x0FFF, %ax
fat_next_done:
    popw %dx
    popw %bx
    ret

disk_read_sector:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    pushw %es
    xorw %dx, %dx
    movw $18, %bp
    divw %bp
    incb %dl
    movb %dl, %cs:disk_sector
    xorw %dx, %dx
    movw $2, %bp
    divw %bp
    movb %al, %ch
    movb %dl, %dh
    movb %cs:disk_sector, %cl
    movb %cs:boot_drive, %dl
    movb $0x02, %ah
    movb $1, %al
    int $0x13
    pushf
    popw %cs:disk_flags
    popw %es
    popw %bp
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    pushw %cs:disk_flags
    popf
    ret

loader_disk_error:
    movw $disk_error, %si
    jmp loader_print_error
loader_kernel_missing:
    movw $kernel_missing, %si
    jmp loader_print_error
loader_kernel_invalid:
    movw $kernel_invalid, %si
loader_print_error:
    lodsb
    testb %al, %al
    jz loader_halt
    movb $0x0E, %ah
    movb $0, %bh
    int $0x10
    jmp loader_print_error
loader_halt:
    cli
1:
    hlt
    jmp 1b

.section .text
kernel_name:
    .ascii "KERNEL  SYS"
disk_error:
    .asciz "MiniSO-DOS: disk read error"
kernel_missing:
    .asciz "MiniSO-DOS: KERNEL.SYS missing"
kernel_invalid:
    .asciz "MiniSO-DOS: invalid KERNEL.SYS"

.section .text
boot_drive:
    .byte 0
disk_sector:
    .byte 0
disk_flags:
    .word 0
kernel_cluster:
    .word 0
kernel_size:
    .word 0
kernel_sectors_left:
    .word 0
kernel_load_offset:
    .word 0
