.code16
.section .text
.global fileapi_start

fileapi_start:
    movw %cs, %ax
    movw %ax, %ds
    movw $filename, %dx
    movw $0x3D00, %ax
    int $0x21
    jc fileapi_open_failed
    movw %ax, fileapi_handle

    movw %ax, %bx
    movw $fileapi_buffer, %dx
    movw $16, %cx
    movb $0x3F, %ah
    int $0x21
    jc fileapi_read_failed
    cmpw $16, %ax
    jne fileapi_read_failed
    movw %ax, %cx
    movw $fileapi_buffer, %si
    addw %cx, %si
    movb $'$', (%si)
    movw $fileapi_buffer, %dx
    movb $0x09, %ah
    int $0x21

    movw fileapi_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jc fileapi_close_failed

    movw $directory_name, %dx
    movw $0x3900, %ax
    int $0x21
    jc fileapi_mkdir_failed
    movw $directory_name, %dx
    movw $0x3B00, %ax
    int $0x21
    jc fileapi_chdir_failed

    movw $new_filename, %dx
    movw $0x3C00, %ax
    xorw %cx, %cx
    int $0x21
    jc fileapi_create_failed
    movw %ax, fileapi_handle
    movw %ax, %bx
    movw $write_payload, %dx
    movw $(write_payload_end - write_payload), %cx
    movb $0x40, %ah
    int $0x21
    jc fileapi_write_failed
    cmpw $(write_payload_end - write_payload), %ax
    jne fileapi_write_failed
    movw fileapi_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jc fileapi_close_failed

    movw $new_filename, %dx
    movw $0x3D00, %ax
    int $0x21
    jc fileapi_open_failed
    movw %ax, fileapi_handle
    movw %ax, %bx
    movw $fileapi_buffer, %dx
    movw $(write_payload_end - write_payload), %cx
    movb $0x3F, %ah
    int $0x21
    jc fileapi_read_failed
    cmpw $(write_payload_end - write_payload), %ax
    jne fileapi_read_failed
    movw %ax, %cx
    movw $write_payload, %si
    movw $fileapi_buffer, %di
    cld
    repe cmpsb
    jne fileapi_read_failed
    movw fileapi_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jc fileapi_close_failed

    movw invalid_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jnc fileapi_invalid_handle_failed
    cmpw $6, %ax
    jne fileapi_invalid_handle_failed
    movw $new_filename, %dx
    movw $renamed_filename, %di
    movw %ds, %ax
    movw %ax, %es
    movw $0x5600, %ax
    int $0x21
    jc fileapi_rename_failed
    movw $new_filename, %dx
    movw $0x3D00, %ax
    int $0x21
    jnc fileapi_rename_failed
    cmpw $2, %ax
    jne fileapi_rename_failed
    movw $renamed_filename, %dx
    movb $0x41, %ah
    int $0x21
    jc fileapi_delete_failed
    movw $renamed_filename, %dx
    movw $0x3D00, %ax
    int $0x21
    jnc fileapi_delete_failed
    cmpw $2, %ax
    jne fileapi_delete_failed
    movw $parent_path, %dx
    movw $0x3B00, %ax
    int $0x21
    jc fileapi_chdir_failed
    movw $directory_name, %dx
    movb $0x3A, %ah
    int $0x21
    jc fileapi_rmdir_failed
    movw $root_path, %dx
    movw $0x3B00, %ax
    int $0x21
    jc fileapi_chdir_failed
    movw $0x0FFF, %ax
    movw %ax, %es
    movw %es:3, %ax
    movw %ax, fileapi_mcb_original_size
    movw $1, %bx
    movb $0x48, %ah
    int $0x21
    jnc fileapi_mcb_alloc_expected_fail
    cmpw $8, %ax
    jne fileapi_mcb_alloc_expected_fail
    movw %cs, %ax
    movw %ax, %es
    movw $0x0200, %bx
    movb $0x4A, %ah
    int $0x21
    jc fileapi_mcb_shrink_failed
    movw $0x0040, %bx
    movb $0x48, %ah
    int $0x21
    jc fileapi_mcb_alloc_failed
    movw %ax, fileapi_mcb_segment
    movw %ax, %es
    movb $0x49, %ah
    int $0x21
    jc fileapi_mcb_free_failed
    movw %cs, %ax
    movw %ax, %es
    movw fileapi_mcb_original_size, %bx
    movb $0x4A, %ah
    int $0x21
    jc fileapi_mcb_grow_failed
    xorw %ax, %ax
    movw $success_message, %dx
    jmp fileapi_print_exit

fileapi_open_failed:
    movw $open_error, %dx
    jmp fileapi_fail_exit
fileapi_read_failed:
    movw fileapi_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $read_error, %dx
    jmp fileapi_fail_exit
fileapi_write_failed:
    movw fileapi_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $write_error, %dx
    jmp fileapi_fail_exit
fileapi_create_failed:
    movw $create_error, %dx
    jmp fileapi_fail_exit
fileapi_close_failed:
    movw $close_error, %dx
    jmp fileapi_fail_exit
fileapi_invalid_handle_failed:
    movw $invalid_error, %dx
    jmp fileapi_fail_exit
fileapi_delete_failed:
    movw $delete_error, %dx
    jmp fileapi_fail_exit
fileapi_rename_failed:
    movw $rename_error, %dx
    jmp fileapi_fail_exit
fileapi_mkdir_failed:
    movw $mkdir_error, %dx
    jmp fileapi_fail_exit
fileapi_chdir_failed:
    movw $chdir_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_alloc_expected_fail:
    movw $mcb_alloc_expected_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_shrink_failed:
    cmpw $8, %ax
    jne fileapi_mcb_shrink_invalid
    movw $mcb_shrink_space_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_shrink_invalid:
    movw $mcb_shrink_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_alloc_failed:
    movw $mcb_alloc_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_free_failed:
    movw $mcb_free_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_grow_failed:
    cmpw $8, %ax
    jne fileapi_mcb_grow_invalid
    movw $mcb_grow_space_error, %dx
    jmp fileapi_fail_exit
fileapi_mcb_grow_invalid:
    movw $mcb_grow_error, %dx
    jmp fileapi_fail_exit
fileapi_rmdir_failed:
    cmpw $5, %ax
    je fileapi_rmdir_not_empty
    cmpw $2, %ax
    je fileapi_rmdir_missing
    movw $rmdir_error, %dx
    jmp fileapi_fail_exit
fileapi_rmdir_not_empty:
    movw $rmdir_not_empty_error, %dx
    jmp fileapi_fail_exit
fileapi_rmdir_missing:
    movw $rmdir_missing_error, %dx
    jmp fileapi_fail_exit
fileapi_fail_exit:
    movw $1, %ax
fileapi_print_exit:
    pushw %ax
    movb $0x09, %ah
    int $0x21
    popw %ax
    movb $0x4C, %ah
    int $0x21

filename:
    .asciz "readme.txt"
new_filename:
    .asciz "testfile.txt"
renamed_filename:
    .asciz "renamed.txt"
directory_name:
    .asciz "testdir"
parent_path:
    .asciz ".."
root_path:
    .asciz "A:\\"
write_payload:
    .ascii "Written via INT 21h.\r\n"
write_payload_end:
open_error:
    .asciz "API OPEN FAIL\r\n$"
read_error:
    .asciz "API READ FAIL\r\n$"
write_error:
    .asciz "API WRITE FAIL\r\n$"
create_error:
    .asciz "API CREATE FAIL\r\n$"
close_error:
    .asciz "API CLOSE FAIL\r\n$"
invalid_error:
    .asciz "API BAD HANDLE FAIL\r\n$"
delete_error:
    .asciz "API DELETE FAIL\r\n$"
rename_error:
    .asciz "API RENAME FAIL\r\n$"
mkdir_error:
    .asciz "API MKDIR FAIL\r\n$"
chdir_error:
    .asciz "API CHDIR FAIL\r\n$"
mcb_alloc_expected_error:
    .asciz "API MCB ALLOC DID NOT FAIL AS EXPECTED\r\n$"
mcb_shrink_error:
    .asciz "API MCB RESIZE SHRINK INVALID\r\n$"
mcb_shrink_space_error:
    .asciz "API MCB RESIZE SHRINK NO SPACE\r\n$"
mcb_alloc_error:
    .asciz "API MCB ALLOC FAIL\r\n$"
mcb_free_error:
    .asciz "API MCB FREE FAIL\r\n$"
mcb_grow_error:
    .asciz "API MCB RESIZE GROW INVALID BLOCK\r\n$"
mcb_grow_space_error:
    .asciz "API MCB RESIZE GROW NO SPACE\r\n$"
rmdir_error:
    .asciz "API RMDIR FAIL\r\n$"
rmdir_not_empty_error:
    .asciz "API RMDIR NOT EMPTY\r\n$"
rmdir_missing_error:
    .asciz "API RMDIR MISSING\r\n$"
success_message:
    .asciz " [API OK]\r\n$"
fileapi_buffer:
    .space 64
fileapi_handle:
    .word 0
fileapi_mcb_segment:
    .word 0
fileapi_mcb_original_size:
    .word 0
invalid_handle:
    .word 4
