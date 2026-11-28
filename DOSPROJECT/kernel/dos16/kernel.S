.code16
.section .text
.global kernel_entry

.set ROOT_BUFFER, 0x3000
.set ROOT_ENTRY_COUNT, 224
.set FAT_BUFFER, 0x4C00
.set SECTOR_BUFFER, 0x5E00
.set FAT_FIRST_SECTOR, 8
.set ROOT_FIRST_SECTOR, 26
.set ROOT_SECTOR_COUNT, 14
.set FAT_SECTOR_COUNT, 9
.set DATA_FIRST_SECTOR, 40

kernel_entry:
    cli
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0xC000, %sp
    movb %dl, %cs:data_drive
    call initialize_mcb

    movw $0x3F9, %dx
    xorb %al, %al
    outb %al, %dx
    movw $0x3FB, %dx
    movb $0x80, %al
    outb %al, %dx
    movw $0x3F8, %dx
    movb $1, %al
    outb %al, %dx
    incw %dx
    xorb %al, %al
    outb %al, %dx
    movw $0x3FB, %dx
    movb $3, %al
    outb %al, %dx
    movw $0x3FA, %dx
    movb $0xC7, %al
    outb %al, %dx
    movw $0x3FC, %dx
    movb $0x0B, %al
    outb %al, %dx

    movw $int21_handler, 0x84
    movw $0, 0x86
    movw $int20_handler, 0x80
    movw $0, 0x82
    sti

    movw $banner, %dx
    movb $0x09, %ah
    int $0x21
    movw $introduction, %dx
    movb $0x09, %ah
    int $0x21
    movw $autoexec_filename, %dx
    movw $0x3D00, %ax
    int $0x21
    jc autoexec_open_failed
    movw %ax, batch_handle
    movb $1, batch_active
    movb $1, batch_depth
    jmp batch_read_next
autoexec_open_failed:
    cmpw $2, %ax
    je shell_loop
    movw $batch_open_error_message, %dx
    call print_dos_string
    jmp shell_loop

shell_loop:
    movw $prompt, %dx
    movb $0x09, %ah
    int $0x21
    movw $input_buffer, %dx
    movb $0x0A, %ah
    int $0x21
    call uppercase_input
    call execute_command
    jmp shell_loop

int21_handler:
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    pushw %ds
    pushw %es
    cmpb $0x02, %ah
    je int21_putchar
    cmpb $0x09, %ah
    je int21_putstring
    cmpb $0x0A, %ah
    je int21_readline
    cmpb $0x3D, %ah
    je int21_open_file
    cmpb $0x3C, %ah
    je int21_create_file
    cmpb $0x3E, %ah
    je int21_close_file
    cmpb $0x3F, %ah
    je int21_read_file
    cmpb $0x40, %ah
    je int21_write_file
    cmpb $0x41, %ah
    je int21_delete_file
    cmpb $0x56, %ah
    je int21_rename_file
    cmpb $0x39, %ah
    je int21_make_directory
    cmpb $0x3A, %ah
    je int21_remove_directory
    cmpb $0x3B, %ah
    je int21_change_directory
    cmpb $0x48, %ah
    je int21_allocate_memory
    cmpb $0x49, %ah
    je int21_free_memory
    cmpb $0x4A, %ah
    je int21_resize_memory
    cmpb $0x30, %ah
    je int21_version
    cmpb $0x4C, %ah
    je int21_terminate
    jmp int21_done

int21_putchar:
    movb %dl, %al
    call put_character
    jmp int21_done

int21_putstring:
    movw %dx, %si
int21_putstring_next:
    lodsb
    cmpb $'$', %al
    je int21_done
    call put_character
    jmp int21_putstring_next

int21_readline:
    movw %dx, %di
    movb $0, 1(%di)
    movw %di, %bx
    addw $2, %bx
    movb (%di), %al
    cmpb $1, %al
    jbe int21_readline_done
    decb %al
    movb %al, %cs:input_limit
    xorw %cx, %cx
    xorw %si, %si
int21_readline_next:
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    xorw %ax, %ax
    int $0x16
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    cmpb $0x0D, %al
    je int21_readline_enter
    cmpb $0x08, %al
    je int21_readline_backspace
    testb %al, %al
    jz int21_readline_next
    cmpb %cs:input_limit, %cl
    jae int21_readline_next
    movb %al, (%bx,%si)
    incw %cx
    incw %si
    call put_character
    jmp int21_readline_next
int21_readline_backspace:
    testw %cx, %cx
    jz int21_readline_next
    decw %cx
    decw %si
    movb $0x08, %al
    call put_character
    movb $' ', %al
    call put_character
    movb $0x08, %al
    call put_character
    jmp int21_readline_next
int21_readline_enter:
    movb %cl, 1(%di)
    movb $0x0D, (%bx,%si)
    movb $0x0A, %al
    call put_character
int21_readline_done:
    jmp int21_done

int21_version:
    movw $0x0100, %ax
    jmp int21_done
int21_terminate:
    movw %sp, %bp
    addw $16, %bp
    movw $com_return, %ss:(%bp)
    movw $0, %ss:2(%bp)
    jmp int21_done
int21_done:
    movw %sp, %bp
    addw $20, %bp
    andw $0xFFFE, %ss:(%bp)
    jmp int21_return
int21_api_done:
    pushf
    popw %dx
    movw %sp, %bp
    addw $20, %bp
    testw $1, %dx
    jz int21_api_clear_carry
    orw $1, %ss:(%bp)
    jmp int21_return
int21_api_clear_carry:
    andw $0xFFFE, %ss:(%bp)
int21_return:
    popw %es
    popw %ds
    popw %bp
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    iret

int21_open_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    movb %al, %cs:api_open_mode
    andb $3, %al
    jnz int21_open_access_denied
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_open_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_root_file
    jc int21_open_not_found
    xorw %bx, %bx
    movw $api_handles, %di
    movw $5, %dx
    movw $4, %cx
int21_open_find_slot:
    cmpb $0, (%di)
    je int21_open_slot_found
    addw $32, %di
    incw %dx
    loop int21_open_find_slot
    movw $4, %ax
    stc
    jmp int21_api_done
int21_open_slot_found:
    movb $1, (%di)
    movb $0, 1(%di)
    movw 26(%si), %ax
    movw %ax, 2(%di)
    movw %ax, 4(%di)
    movw $0, 6(%di)
    movw $0, 8(%di)
    movw 28(%si), %ax
    movw %ax, 10(%di)
    movw 30(%si), %ax
    movw %ax, 12(%di)
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw current_directory_cluster, %bx
    movw %bx, 14(%di)
    movw %ax, 16(%di)
    movw %dx, %ax
    clc
    jmp int21_api_done
int21_open_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_open_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_open_not_found:
    movw $2, %ax
    stc
    jmp int21_api_done

int21_create_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    movw %cx, %cs:api_create_attributes
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_create_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call api_allocate_handle
    jc int21_api_done
    call find_root_file
    jc int21_create_new_entry
    testb $0x01, 11(%si)
    jnz int21_create_access_denied
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw 26(%si), %ax
    call load_fat
    jc int21_create_disk_error
    movw 26(%si), %ax
    call free_cluster_chain
    jc int21_create_bad_chain
    call save_fat
    jc int21_create_disk_error
    movw api_entry_index, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %si
    movw $0, 26(%si)
    movw $0, 28(%si)
    movw $0, 30(%si)
    jmp int21_create_save_entry

int21_create_new_entry:
    call find_free_root_entry
    jc int21_create_disk_full
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw $16, %cx
    xorw %ax, %ax
    movw %si, %di
    cld
    rep stosw
    movw $requested_name, %si
    movw api_entry_index, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %di
    movw $11, %cx
    rep movsb
    movb api_create_attributes, %al
    andb $0x27, %al
    jnz int21_create_store_attributes
    movb $0x20, %al
int21_create_store_attributes:
    movw %di, %bx
    subw $11, %bx
    movb %al, 11(%bx)

int21_create_save_entry:
    call save_current_directory
    jc int21_create_disk_error
    movw api_handle_pointer, %di
    movb $1, (%di)
    movb $2, 1(%di)
    movw $0, 2(%di)
    movw $0, 4(%di)
    movw $0, 6(%di)
    movw $0, 8(%di)
    movw $0, 10(%di)
    movw $0, 12(%di)
    movw current_directory_cluster, %ax
    movw %ax, 14(%di)
    movw api_entry_index, %ax
    movw %ax, 16(%di)
    movw $0, 18(%di)
    movw api_new_handle, %ax
    clc
    jmp int21_api_done
int21_create_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_create_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_create_disk_full:
    movw $112, %ax
    stc
    jmp int21_api_done
int21_create_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_create_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_close_file:
    xorw %ax, %ax
    movw %ax, %ds
    call api_find_handle
    jc int21_api_done
    movb $0, (%di)
    xorw %ax, %ax
    clc
    jmp int21_api_done

int21_read_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_user_offset
    movw %cx, %cs:api_request_left
    movw %bx, %cs:api_user_handle
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %cs:api_user_handle, %bx
    call api_find_handle
    jc int21_api_done
    cmpb $0, 1(%di)
    jne int21_read_access_denied
    movw %di, api_handle_pointer
    movw $0, api_read_count
    cmpw $0, api_request_left
    je int21_read_complete
    call load_fat
    jc int21_read_disk_error

int21_read_next_chunk:
    movw api_request_left, %ax
    testw %ax, %ax
    jz int21_read_complete
    movw api_handle_pointer, %di
    movw 8(%di), %ax
    cmpw 12(%di), %ax
    ja int21_read_complete
    jb int21_read_file_has_data
    movw 6(%di), %ax
    cmpw 10(%di), %ax
    jae int21_read_complete
int21_read_file_has_data:
    movw 10(%di), %ax
    subw 6(%di), %ax
    movw %ax, api_file_left_low
    movw 12(%di), %ax
    sbbw 8(%di), %ax
    movw %ax, api_file_left_high
    movw 6(%di), %ax
    andw $0x01FF, %ax
    movw %ax, api_sector_offset
    movw $512, %ax
    subw api_sector_offset, %ax
    cmpw api_request_left, %ax
    jbe int21_read_limit_request
    movw api_request_left, %ax
int21_read_limit_request:
    cmpw $0, api_file_left_high
    jne int21_read_chunk_ready
    cmpw api_file_left_low, %ax
    jbe int21_read_chunk_ready
    movw api_file_left_low, %ax
int21_read_chunk_ready:
    testw %ax, %ax
    jz int21_read_complete
    movw %ax, api_chunk_size
    movw 4(%di), %ax
    cmpw $2, %ax
    jb int21_read_bad_chain
    cmpw $2842, %ax
    jae int21_read_bad_chain
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc int21_read_disk_error
    movw $SECTOR_BUFFER, %si
    addw api_sector_offset, %si
    movw api_user_offset, %di
    movw api_chunk_size, %cx
    movw api_user_segment, %ax
    movw %ax, %es
    cld
    rep movsb
    movw %di, api_user_offset
    movw api_handle_pointer, %di
    movw api_chunk_size, %ax
    addw %ax, 6(%di)
    adcw $0, 8(%di)
    addw %ax, api_read_count
    subw %ax, api_request_left
    movw 6(%di), %ax
    andw $0x01FF, %ax
    jnz int21_read_next_chunk
    movw 8(%di), %ax
    cmpw 12(%di), %ax
    ja int21_read_complete
    jb int21_read_advance_cluster
    movw 6(%di), %ax
    cmpw 10(%di), %ax
    jae int21_read_complete
int21_read_advance_cluster:
    movw 4(%di), %ax
    call fat_next_cluster
    cmpw $2, %ax
    jb int21_read_bad_chain
    cmpw $2842, %ax
    jae int21_read_bad_chain
    movw api_handle_pointer, %di
    movw %ax, 4(%di)
    jmp int21_read_next_chunk

int21_read_complete:
    movw api_read_count, %ax
    clc
    jmp int21_api_done
int21_read_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_read_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_read_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_write_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_user_offset
    movw %cx, %cs:api_request_left
    movw %bx, %cs:api_user_handle
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %cs:api_user_handle, %bx
    call api_find_handle
    jc int21_api_done
    cmpb $0, 1(%di)
    je int21_write_access_denied
    movw %di, api_handle_pointer
    movw $0, api_read_count
    cmpw $0, api_request_left
    je int21_write_complete
    call load_fat
    jc int21_write_disk_error

int21_write_next_chunk:
    movw api_handle_pointer, %di
    cmpw $0, 4(%di)
    jne int21_write_cluster_ready
    cmpw $0, 2(%di)
    je int21_write_allocate_first
    cmpw $0, 18(%di)
    je int21_write_bad_chain
    call allocate_cluster
    jc int21_write_disk_error
    movw %ax, fs_allocated_cluster
    movw 18(%di), %ax
    movw fs_allocated_cluster, %dx
    call fat_set_entry
    movw api_handle_pointer, %di
    movw fs_allocated_cluster, %ax
    movw %ax, 4(%di)
    jmp int21_write_cluster_ready
int21_write_allocate_first:
    call allocate_cluster
    jc int21_write_disk_error
    movw api_handle_pointer, %di
    movw %ax, 2(%di)
    movw %ax, 4(%di)

int21_write_cluster_ready:
    movw api_request_left, %ax
    testw %ax, %ax
    jz int21_write_flush
    movw 6(%di), %ax
    andw $0x01FF, %ax
    movw %ax, api_sector_offset
    movw $512, %ax
    subw api_sector_offset, %ax
    cmpw api_request_left, %ax
    jbe int21_write_chunk_ready
    movw api_request_left, %ax
int21_write_chunk_ready:
    movw %ax, api_chunk_size
    movw 4(%di), %ax
    cmpw $2, %ax
    jb int21_write_bad_chain
    cmpw $2842, %ax
    jae int21_write_bad_chain
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc int21_write_disk_error
    movw api_user_segment, %ax
    movw api_user_offset, %si
    movw api_chunk_size, %cx
    movw $SECTOR_BUFFER, %di
    addw api_sector_offset, %di
    pushw %ds
    movw %ax, %ds
    xorw %ax, %ax
    movw %ax, %es
    cld
    rep movsb
    movw %si, %cs:api_user_offset
    popw %ds
    movw api_handle_pointer, %di
    movw 4(%di), %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_write_sector
    jc int21_write_disk_error
    movw api_handle_pointer, %di
    movw api_chunk_size, %ax
    addw %ax, 6(%di)
    adcw $0, 8(%di)
    movw 8(%di), %ax
    cmpw 12(%di), %ax
    ja int21_write_update_size
    jb int21_write_keep_size
    movw 6(%di), %ax
    cmpw 10(%di), %ax
    jbe int21_write_keep_size
int21_write_update_size:
    movw 6(%di), %ax
    movw %ax, 10(%di)
    movw 8(%di), %ax
    movw %ax, 12(%di)
int21_write_keep_size:
    movw api_chunk_size, %ax
    addw %ax, api_read_count
    subw %ax, api_request_left
    movw 6(%di), %ax
    andw $0x01FF, %ax
    jnz int21_write_next_chunk
    movw 4(%di), %ax
    movw %ax, 18(%di)
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jae int21_write_end_chain
    cmpw $2, %ax
    jb int21_write_bad_chain
    cmpw $2842, %ax
    jae int21_write_bad_chain
    movw api_handle_pointer, %di
    movw %ax, 4(%di)
    jmp int21_write_next_chunk
int21_write_end_chain:
    movw api_handle_pointer, %di
    movw $0, 4(%di)
    jmp int21_write_next_chunk

int21_write_flush:
    call save_fat
    jc int21_write_disk_error
    call api_update_handle_entry
    jc int21_write_disk_error
int21_write_complete:
    movw api_read_count, %ax
    clc
    jmp int21_api_done
int21_write_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_write_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_write_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_delete_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_delete_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_root_file
    jc int21_delete_not_found
    testb $0x11, 11(%si)
    jnz int21_delete_access_denied
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw $api_handles, %di
    movw $4, %cx
int21_delete_check_open:
    cmpb $0, (%di)
    je int21_delete_next_handle
    movw 14(%di), %ax
    cmpw current_directory_cluster, %ax
    jne int21_delete_next_handle
    movw 16(%di), %ax
    cmpw api_entry_index, %ax
    je int21_delete_access_denied
int21_delete_next_handle:
    addw $32, %di
    loop int21_delete_check_open
    call load_fat
    jc int21_delete_disk_error
    movw 26(%si), %ax
    call free_cluster_chain
    jc int21_delete_bad_chain
    call save_fat
    jc int21_delete_disk_error
    movb $0xE5, (%si)
    call save_current_directory
    jc int21_delete_disk_error
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_delete_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_delete_not_found:
    movw $2, %ax
    stc
    jmp int21_api_done
int21_delete_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_delete_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_delete_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_rename_file:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    movw %es, %ax
    movw %ax, %cs:api_new_path_segment
    movw %di, %cs:api_new_path_offset
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_rename_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_directory_entry
    jc int21_rename_not_found
    testb $0x01, 11(%si)
    jnz int21_rename_access_denied
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw current_directory_cluster, %ax
    movw %ax, api_parent_directory

    movw %cs:api_new_path_segment, %ax
    movw %ax, %cs:api_user_segment
    movw %cs:api_new_path_offset, %ax
    movw %ax, %cs:api_path_offset
    call api_parse_path
    jc int21_rename_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_directory_entry
    jc int21_rename_store
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    cmpw api_entry_index, %ax
    je int21_rename_success
    jmp int21_rename_access_denied
int21_rename_store:
    movw api_entry_index, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %di
    movw $requested_name, %si
    movw $11, %cx
    cld
    rep movsb
    movw api_parent_directory, %ax
    movw %ax, current_directory_cluster
    call save_current_directory
    jc int21_rename_disk_error
int21_rename_success:
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_rename_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_rename_not_found:
    movw $2, %ax
    stc
    jmp int21_api_done
int21_rename_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_rename_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_make_directory:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_mkdir_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_directory_entry
    jnc int21_mkdir_exists
    call find_free_root_entry
    jc int21_mkdir_disk_full
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw current_directory_cluster, %ax
    movw %ax, api_parent_directory
    call load_fat
    jc int21_mkdir_disk_error
    call allocate_cluster
    jc int21_mkdir_disk_full
    movw %ax, api_new_directory_cluster
    movb $'.', SECTOR_BUFFER
    movb $0x10, SECTOR_BUFFER+11
    movw %ax, SECTOR_BUFFER+26
    movb $'.', SECTOR_BUFFER+32
    movb $'.', SECTOR_BUFFER+33
    movb $0x10, SECTOR_BUFFER+43
    movw api_parent_directory, %dx
    movw %dx, SECTOR_BUFFER+58
    movw api_new_directory_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_write_sector
    jc int21_mkdir_disk_error
    call save_fat
    jc int21_mkdir_disk_error
    movw api_entry_index, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %di
    movw %di, %bx
    movw $16, %cx
    xorw %ax, %ax
    cld
    rep stosw
    movw $requested_name, %si
    movw %bx, %di
    movw $11, %cx
    rep movsb
    movw %bx, %di
    movb $0x10, 11(%di)
    movw api_new_directory_cluster, %ax
    movw %ax, 26(%di)
    call save_current_directory
    jc int21_mkdir_disk_error
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_mkdir_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_mkdir_exists:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_mkdir_disk_full:
    movw $112, %ax
    stc
    jmp int21_api_done
int21_mkdir_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_remove_directory:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    call api_parse_path
    jc int21_rmdir_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_directory_entry
    jc int21_rmdir_not_found
    testb $0x10, 11(%si)
    jz int21_rmdir_not_found
    movw 26(%si), %ax
    cmpw current_directory_cluster, %ax
    je int21_rmdir_access_denied
    cmpw $2, %ax
    jb int21_rmdir_bad_chain
    cmpw $2842, %ax
    jae int21_rmdir_bad_chain
    movw %ax, api_new_directory_cluster
    movw current_directory_cluster, %ax
    movw %ax, api_parent_directory
    movw %si, %ax
    subw $ROOT_BUFFER, %ax
    shrw $5, %ax
    movw %ax, api_entry_index
    movw api_new_directory_cluster, %ax
    movw %ax, api_directory_cluster
    call load_directory
    jc int21_rmdir_disk_error
    movw $(ROOT_BUFFER + 64), %si
    movw api_directory_entry_count, %cx
    subw $2, %cx
int21_rmdir_check_empty:
    cmpb $0, (%si)
    je int21_rmdir_empty
    cmpb $0xE5, (%si)
    je int21_rmdir_next_entry
    jmp int21_rmdir_access_denied
int21_rmdir_next_entry:
    addw $32, %si
    loop int21_rmdir_check_empty
int21_rmdir_empty:
    call load_fat
    jc int21_rmdir_disk_error
    movw api_new_directory_cluster, %ax
    call free_cluster_chain
    jc int21_rmdir_bad_chain
    call save_fat
    jc int21_rmdir_disk_error
    movw api_parent_directory, %ax
    movw %ax, api_directory_cluster
    call load_directory
    jc int21_rmdir_disk_error
    movw api_entry_index, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %si
    movb $0xE5, (%si)
    call save_directory
    jc int21_rmdir_disk_error
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_rmdir_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_rmdir_not_found:
    movw $2, %ax
    stc
    jmp int21_api_done
int21_rmdir_access_denied:
    movw $5, %ax
    stc
    jmp int21_api_done
int21_rmdir_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_rmdir_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_change_directory:
    movw %ds, %ax
    movw %ax, %cs:api_user_segment
    movw %dx, %cs:api_path_offset
    movw %es, %cs:api_new_path_segment
    movw %di, %cs:api_new_path_offset
    movw %ds, %ax
    movw %ax, %es
    movw %dx, %si
    movb %es:(%si), %al
    cmpb $'.', %al
    jne int21_chdir_check_root
    movb %es:1(%si), %al
    testb %al, %al
    jz int21_chdir_same
    cmpb $'.', %al
    jne int21_chdir_parse_name
    cmpb $0, %es:2(%si)
    jne int21_chdir_parse_name
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    cmpw $0, current_directory_cluster
    je int21_chdir_same
    movw current_directory_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc int21_chdir_disk_error
    cmpb $'.', SECTOR_BUFFER+32
    jne int21_chdir_bad_chain
    cmpb $'.', SECTOR_BUFFER+33
    jne int21_chdir_bad_chain
    movw SECTOR_BUFFER+58, %ax
    movw %ax, current_directory_cluster
    jmp int21_chdir_success
int21_chdir_check_root:
    cmpb $92, %al
    jne int21_chdir_check_drive_root
    cmpb $0, %es:1(%si)
    je int21_chdir_set_root
    jmp int21_chdir_parse_name
int21_chdir_check_drive_root:
    cmpb $'a', %al
    jb int21_chdir_check_drive_upper
    cmpb $'z', %al
    ja int21_chdir_check_drive_upper
    subb $32, %al
int21_chdir_check_drive_upper:
    cmpb $'A', %al
    jne int21_chdir_parse_name
    cmpb $':', %es:1(%si)
    jne int21_chdir_parse_name
    cmpb $92, %es:2(%si)
    jne int21_chdir_parse_name
    cmpb $0, %es:3(%si)
    je int21_chdir_set_root
int21_chdir_parse_name:
    xorw %ax, %ax
    movw %ax, %ds
    call api_parse_path
    jc int21_chdir_bad_name
    xorw %ax, %ax
    movw %ax, %es
    call find_directory_entry
    jc int21_chdir_not_found
    testb $0x10, 11(%si)
    jz int21_chdir_not_found
    movw 26(%si), %ax
    cmpw $2, %ax
    jb int21_chdir_bad_chain
    cmpw $2842, %ax
    jae int21_chdir_bad_chain
    movw %ax, current_directory_cluster
    jmp int21_chdir_success
int21_chdir_set_root:
    movw $0, current_directory_cluster
int21_chdir_same:
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_chdir_success:
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_chdir_bad_name:
    movw $123, %ax
    stc
    jmp int21_api_done
int21_chdir_not_found:
    movw $3, %ax
    stc
    jmp int21_api_done
int21_chdir_bad_chain:
    movw $23, %ax
    stc
    jmp int21_api_done
int21_chdir_disk_error:
    movw $23, %ax
    stc
    jmp int21_api_done

int21_allocate_memory:
    movw %bx, %cs:api_mcb_request
    xorw %ax, %ax
    movw %ax, %ds
    movw $0x0FFF, api_mcb_scan
    movw $0, api_mcb_maximum
    cmpw $0, api_mcb_request
    je int21_allocate_memory_failed
int21_allocate_memory_next:
    movw api_mcb_scan, %ax
    movw %ax, %es
    cmpb $'M', %es:0
    je int21_allocate_memory_valid_header
    cmpb $'Z', %es:0
    jne int21_memory_invalid_chain
int21_allocate_memory_valid_header:
    cmpw $0, %es:1
    jne int21_allocate_memory_advance
    movw %es:3, %ax
    cmpw api_mcb_maximum, %ax
    jbe int21_allocate_memory_check_size
    movw %ax, api_mcb_maximum
int21_allocate_memory_check_size:
    cmpw api_mcb_request, %ax
    jb int21_allocate_memory_advance
    movw %ax, api_mcb_old_size
    subw api_mcb_request, %ax
    cmpw $2, %ax
    jb int21_allocate_memory_take_whole
    movb %es:0, %al
    movb %al, api_mcb_saved_type
    movw api_mcb_scan, %ax
    addw api_mcb_request, %ax
    incw %ax
    movw %ax, api_mcb_new_segment
    movw api_mcb_request, %ax
    movw %ax, %es:3
    movw $0x1000, %es:1
    movb $'M', %es:0
    movw api_mcb_new_segment, %ax
    movw %ax, %es
    movb api_mcb_saved_type, %al
    movb %al, %es:0
    movw $0, %es:1
    movw api_mcb_old_size, %ax
    subw api_mcb_request, %ax
    decw %ax
    movw %ax, %es:3
    jmp int21_allocate_memory_success
int21_allocate_memory_take_whole:
    movw $0x1000, %es:1
int21_allocate_memory_success:
    movw api_mcb_scan, %ax
    incw %ax
    clc
    jmp int21_api_done
int21_allocate_memory_advance:
    cmpb $'Z', %es:0
    je int21_allocate_memory_failed
    movw %es:3, %ax
    incw %ax
    addw api_mcb_scan, %ax
    movw %ax, api_mcb_scan
    jmp int21_allocate_memory_next
int21_allocate_memory_failed:
    movw api_mcb_maximum, %bx
    movw $8, %ax
    stc
    jmp int21_api_done

int21_free_memory:
    movw %es, %ax
    cmpw $0x1001, %ax
    jb int21_memory_invalid_block
    decw %ax
    movw %ax, %cs:api_mcb_target
    xorw %ax, %ax
    movw %ax, %ds
    call mcb_find_target
    jc int21_memory_invalid_block
    cmpw $0x1000, %es:1
    jne int21_memory_invalid_owner
    movw $0, %es:1
    call mcb_coalesce
    xorw %ax, %ax
    clc
    jmp int21_api_done

int21_resize_memory:
    movw %bx, %cs:api_mcb_request
    movw %es, %ax
    cmpw $0x1000, %ax
    jb int21_memory_invalid_block
    decw %ax
    movw %ax, %cs:api_mcb_target
    xorw %ax, %ax
    movw %ax, %ds
    call mcb_find_target
    jc int21_memory_invalid_block
    cmpw $0x1000, %es:1
    jne int21_memory_invalid_owner
    movw %es:3, %ax
    movw %ax, api_mcb_old_size
    cmpw $0, api_mcb_request
    je int21_resize_memory_no_space
    cmpw api_mcb_request, %ax
    je int21_memory_success
    jb int21_resize_memory_grow
    subw api_mcb_request, %ax
    cmpw $2, %ax
    jb int21_memory_success
    movb %es:0, %al
    movb %al, api_mcb_saved_type
    movw api_mcb_target, %ax
    addw api_mcb_request, %ax
    incw %ax
    movw %ax, api_mcb_new_segment
    movw api_mcb_request, %ax
    movw %ax, %es:3
    movb $'M', %es:0
    movw api_mcb_new_segment, %ax
    movw %ax, %es
    movb api_mcb_saved_type, %al
    movb %al, %es:0
    movw $0, %es:1
    movw api_mcb_old_size, %ax
    subw api_mcb_request, %ax
    decw %ax
    movw %ax, %es:3
    call mcb_coalesce
    jmp int21_memory_success

int21_resize_memory_grow:
    cmpb $'Z', %es:0
    je int21_resize_memory_no_space
    movw api_mcb_old_size, %ax
    addw api_mcb_target, %ax
    incw %ax
    movw %ax, api_mcb_next
    movw %ax, %es
    cmpb $'M', %es:0
    je int21_resize_memory_next_valid
    cmpb $'Z', %es:0
    jne int21_resize_memory_no_space
int21_resize_memory_next_valid:
    cmpw $0, %es:1
    jne int21_resize_memory_no_space
    movb %es:0, %al
    movb %al, api_mcb_saved_type
    movw %es:3, %ax
    addw api_mcb_old_size, %ax
    incw %ax
    movw %ax, api_mcb_combined_size
    cmpw api_mcb_request, %ax
    jb int21_resize_memory_combined_error
    subw api_mcb_request, %ax
    cmpw $2, %ax
    jb int21_resize_memory_take_combined
    movw api_mcb_target, %dx
    movw %dx, %es
    movw api_mcb_request, %ax
    movw %ax, %es:3
    movb $'M', %es:0
    movw api_mcb_target, %ax
    addw api_mcb_request, %ax
    incw %ax
    movw %ax, %es
    movb api_mcb_saved_type, %al
    movb %al, %es:0
    movw $0, %es:1
    movw api_mcb_combined_size, %ax
    subw api_mcb_request, %ax
    decw %ax
    movw %ax, %es:3
    jmp int21_memory_success
int21_resize_memory_take_combined:
    movw api_mcb_target, %ax
    movw %ax, %es
    movw api_mcb_combined_size, %ax
    movw %ax, %es:3
    movb api_mcb_saved_type, %al
    movb %al, %es:0
    jmp int21_memory_success
int21_resize_memory_combined_error:
    movw api_mcb_combined_size, %bx
    jmp int21_resize_memory_error
int21_resize_memory_no_space:
    movw api_mcb_old_size, %bx
int21_resize_memory_error:
    movw $8, %ax
    stc
    jmp int21_api_done
int21_memory_success:
    xorw %ax, %ax
    clc
    jmp int21_api_done
int21_memory_invalid_chain:
    movw $7, %ax
    stc
    jmp int21_api_done
int21_memory_invalid_block:
    movw $9, %ax
    stc
    jmp int21_api_done
int21_memory_invalid_owner:
    movw $9, %ax
    stc
    jmp int21_api_done

mcb_find_target:
    movw $0x0FFF, api_mcb_scan
mcb_find_target_next:
    movw api_mcb_scan, %ax
    cmpw api_mcb_target, %ax
    je mcb_find_target_found
    movw %ax, %es
    cmpb $'M', %es:0
    je mcb_find_target_advance
    cmpb $'Z', %es:0
    jne mcb_find_target_failed
    stc
    ret
mcb_find_target_advance:
    movw %es:3, %ax
    incw %ax
    addw api_mcb_scan, %ax
    movw %ax, api_mcb_scan
    jmp mcb_find_target_next
mcb_find_target_found:
    movw api_mcb_scan, %ax
    movw %ax, %es
    clc
    ret
mcb_find_target_failed:
    stc
    ret

mcb_coalesce:
    movw $0x0FFF, api_mcb_scan
mcb_coalesce_next:
    movw api_mcb_scan, %ax
    movw %ax, %es
    cmpw $0, %es:1
    jne mcb_coalesce_advance
    cmpb $'Z', %es:0
    je mcb_coalesce_done
    movw %es:3, %ax
    incw %ax
    addw api_mcb_scan, %ax
    movw %ax, api_mcb_next
    movw %ax, %es
    cmpb $'M', %es:0
    je mcb_coalesce_next_valid
    cmpb $'Z', %es:0
    jne mcb_coalesce_done
mcb_coalesce_next_valid:
    cmpw $0, %es:1
    jne mcb_coalesce_advance
    movb %es:0, %al
    movb %al, api_mcb_saved_type
    movw %es:3, %ax
    incw %ax
    movw api_mcb_scan, %dx
    movw %dx, %es
    addw %ax, %es:3
    movb api_mcb_saved_type, %al
    movb %al, %es:0
    jmp mcb_coalesce_next
mcb_coalesce_advance:
    movw api_mcb_scan, %ax
    movw %ax, %es
    cmpb $'Z', %es:0
    je mcb_coalesce_done
    movw %es:3, %ax
    incw %ax
    addw api_mcb_scan, %ax
    movw %ax, api_mcb_scan
    jmp mcb_coalesce_next
mcb_coalesce_done:
    ret

initialize_mcb:
    pushw %ax
    pushw %bx
    pushw %es
    movw $0x0FFF, %ax
    movw %ax, %es
    movb $'Z', %es:0
    movw $0x1000, %es:1
    int $0x12
    shlw $6, %ax
    subw $0x1000, %ax
    movw $0x0FFF, %bx
    movw %bx, %es
    movw %ax, %es:3
    popw %es
    popw %bx
    popw %ax
    ret

api_find_handle:
    cmpw $5, %bx
    jb api_find_handle_invalid
    cmpw $8, %bx
    ja api_find_handle_invalid
    subw $5, %bx
    shlw $5, %bx
    movw $api_handles, %di
    addw %bx, %di
    cmpb $1, (%di)
    jne api_find_handle_invalid
    clc
    ret
api_find_handle_invalid:
    movw $6, %ax
    stc
    ret

api_allocate_handle:
    movw $api_handles, %di
    movw $5, %dx
    movw $4, %cx
api_allocate_handle_next:
    cmpb $0, (%di)
    je api_allocate_handle_found
    addw $32, %di
    incw %dx
    loop api_allocate_handle_next
    movw $4, %ax
    stc
    ret
api_allocate_handle_found:
    movw %di, api_handle_pointer
    movw %dx, api_new_handle
    clc
    ret

api_parse_path:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    xorw %ax, %ax
    movw %ax, %es
    movw $requested_name, %di
    movw $11, %cx
    movb $' ', %al
    cld
    rep stosb
    movw %cs:api_user_segment, %ax
    movw %ax, %es
    movw %cs:api_path_offset, %si
    movb $0, filename_base_count
    movb $0, filename_extension_count
    movb $0, filename_extension_mode
    movw $13, %cx
api_parse_path_next:
    testw %cx, %cx
    jz api_parse_path_invalid
    movb %es:(%si), %al
    incw %si
    decw %cx
    testb %al, %al
    jz api_parse_path_validate
    cmpb $' ', %al
    je api_parse_path_invalid
    cmpb $'/', %al
    je api_parse_path_invalid
    cmpb $92, %al
    je api_parse_path_invalid
    cmpb $':', %al
    je api_parse_path_invalid
    cmpb $'.', %al
    je api_parse_path_dot
    cmpb $'a', %al
    jb api_parse_path_character_ready
    cmpb $'z', %al
    ja api_parse_path_character_ready
    subb $32, %al
api_parse_path_character_ready:
    cmpb $0, filename_extension_mode
    jne api_parse_path_extension
    cmpb $8, filename_base_count
    jae api_parse_path_invalid
    xorw %bx, %bx
    movb filename_base_count, %bl
    movb %al, requested_name(%bx)
    incb filename_base_count
    jmp api_parse_path_next
api_parse_path_extension:
    cmpb $3, filename_extension_count
    jae api_parse_path_invalid
    xorw %bx, %bx
    movb filename_extension_count, %bl
    addw $8, %bx
    movb %al, requested_name(%bx)
    incb filename_extension_count
    jmp api_parse_path_next
api_parse_path_dot:
    cmpb $0, filename_extension_mode
    jne api_parse_path_invalid
    cmpb $0, filename_base_count
    je api_parse_path_invalid
    movb $1, filename_extension_mode
    jmp api_parse_path_next
api_parse_path_validate:
    cmpb $0, filename_base_count
    je api_parse_path_invalid
    cmpb $1, filename_extension_mode
    jne api_parse_path_valid
    cmpb $0, filename_extension_count
    je api_parse_path_invalid
api_parse_path_valid:
    clc
    jmp api_parse_path_done
api_parse_path_invalid:
    stc
api_parse_path_done:
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

find_free_root_entry:
    call load_current_directory
    jc find_free_root_entry_done
    movw $ROOT_BUFFER, %si
    movw api_directory_entry_count, %cx
find_free_root_entry_next:
    cmpb $0, (%si)
    je find_free_root_entry_found
    cmpb $0xE5, (%si)
    je find_free_root_entry_found
    addw $32, %si
    loop find_free_root_entry_next
    cmpw $0, current_directory_cluster
    je find_free_root_entry_full
    cmpw $ROOT_ENTRY_COUNT, api_directory_entry_count
    jae find_free_root_entry_full
    call load_fat
    jc find_free_root_entry_done
    movw api_directory_entry_count, %ax
    movw %ax, api_directory_old_entry_count
    movw api_directory_cluster_count, %bx
    decw %bx
    shlw $1, %bx
    addw $api_directory_clusters, %bx
    movw (%bx), %ax
    movw %ax, api_directory_previous_cluster
    call allocate_cluster
    jc find_free_root_entry_done
    movw %ax, api_directory_new_cluster
    movw api_directory_previous_cluster, %ax
    movw api_directory_new_cluster, %dx
    call fat_set_entry
    call save_fat
    jc find_free_root_entry_done
    movw api_directory_cluster_count, %bx
    shlw $1, %bx
    addw $api_directory_clusters, %bx
    movw api_directory_new_cluster, %ax
    movw %ax, (%bx)
    incw api_directory_cluster_count
    movw api_directory_old_entry_count, %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, api_directory_new_buffer_offset
    movw api_directory_old_entry_count, %ax
    addw $16, %ax
    movw %ax, api_directory_entry_count
    movw api_directory_new_buffer_offset, %di
    xorw %ax, %ax
    movw $256, %cx
    cld
    rep stosw
    movw api_directory_new_buffer_offset, %si
    clc
    ret
find_free_root_entry_found:
    clc
find_free_root_entry_done:
    ret
find_free_root_entry_full:
    stc
    ret

api_update_handle_entry:
    movw api_handle_pointer, %di
    movw 14(%di), %ax
    movw %ax, api_directory_cluster
    call load_directory
    jc api_update_handle_entry_done
    movw api_handle_pointer, %di
    movw 16(%di), %ax
    shlw $5, %ax
    addw $ROOT_BUFFER, %ax
    movw %ax, %si
    movw 2(%di), %ax
    movw %ax, 26(%si)
    movw 10(%di), %ax
    movw %ax, 28(%si)
    movw 12(%di), %ax
    movw %ax, 30(%si)
    call save_directory
api_update_handle_entry_done:
    ret

put_character:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    movb %al, %cs:serial_character
    cmpb $0, %cs:redirect_active
    je put_character_console
    movb %al, %cs:redirect_character
    pushw %ds
    pushw %es
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %cs:redirect_handle, %bx
    movw $redirect_character, %dx
    movw $1, %cx
    movb $0x40, %ah
    int $0x21
    cmpw $1, %ax
    je put_character_redirect_restore
    movb $1, %cs:redirect_error
put_character_redirect_restore:
    popw %es
    popw %ds
    jmp put_character_restore
put_character_console:
    movb $0x0E, %ah
    movb $0, %bh
    int $0x10
    movw $0x3FD, %dx
    movw $0xFFFF, %cx
put_character_wait:
    inb %dx, %al
    testb $0x20, %al
    jnz put_character_send
    loop put_character_wait
    jmp put_character_restore
put_character_send:
    movw $0x3F8, %dx
    movb %cs:serial_character, %al
    outb %al, %dx
put_character_restore:
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

uppercase_input:
    pushw %ax
    pushw %cx
    pushw %si
    movw $input_buffer, %si
    movb 1(%si), %cl
    xorb %ch, %ch
    addw $2, %si
uppercase_input_next:
    jcxz uppercase_input_done
    cmpb $'a', (%si)
    jb uppercase_input_advance
    cmpb $'z', (%si)
    ja uppercase_input_advance
    subb $32, (%si)
uppercase_input_advance:
    incw %si
    loop uppercase_input_next
uppercase_input_done:
    popw %si
    popw %cx
    popw %ax
    ret

execute_command:
    call shell_parse_redirection
    jc execute_redirect_invalid
    call execute_command_dispatch
    call shell_finish_redirection
    ret
execute_redirect_invalid:
    movw $redirect_error_message, %dx
    call print_dos_string
    ret

execute_command_dispatch:
    cmpb $0, input_buffer+1
    je execute_done
    cmpb $':', input_buffer+2
    je execute_done
    cmpb $'R', input_buffer+2
    jne execute_check_help
    cmpb $'E', input_buffer+3
    jne execute_check_help
    cmpb $'M', input_buffer+4
    jne execute_check_help
    cmpb $' ', input_buffer+5
    je execute_done
    cmpb $0x0D, input_buffer+5
    je execute_done
execute_check_help:
    movw $input_buffer+2, %si
    movw $command_help, %di
    call compare_command
    je execute_help
    movw $input_buffer+2, %si
    movw $command_ver, %di
    call compare_command
    je execute_version
    movw $input_buffer+2, %si
    movw $command_shift, %di
    call compare_command
    je execute_shift
    cmpb $'P', input_buffer+2
    jne execute_check_memory
    cmpb $'A', input_buffer+3
    jne execute_check_memory
    cmpb $'T', input_buffer+4
    jne execute_check_memory
    cmpb $'H', input_buffer+5
    jne execute_check_memory
    cmpb $0x0D, input_buffer+6
    je execute_path
    cmpb $' ', input_buffer+6
    je execute_path
    cmpb $'=', input_buffer+6
    je execute_path
execute_check_memory:
    movw $input_buffer+2, %si
    movw $command_mem, %di
    call compare_command
    je execute_memory
    movw $input_buffer+2, %si
    movw $command_cls, %di
    call compare_command
    je execute_clear
    movw $input_buffer+2, %si
    movw $command_echo, %di
    call compare_prefix
    je execute_echo
    movw $input_buffer+2, %si
    movw $command_dir, %di
    call compare_command
    je execute_directory
    cmpb $'D', input_buffer+2
    jne execute_check_type
    cmpb $'I', input_buffer+3
    jne execute_check_type
    cmpb $'R', input_buffer+4
    jne execute_check_type
    cmpb $' ', input_buffer+5
    je execute_directory
execute_check_type:
    movw $input_buffer+2, %si
    movw $command_type, %di
    call compare_prefix
    je execute_type
    cmpb $'C', input_buffer+2
    jne execute_check_change_directory
    cmpb $'A', input_buffer+3
    jne execute_check_change_directory
    cmpb $'L', input_buffer+4
    jne execute_check_change_directory
    cmpb $'L', input_buffer+5
    jne execute_check_change_directory
    cmpb $' ', input_buffer+6
    je execute_call
execute_check_change_directory:
    movw $input_buffer+2, %si
    cmpb $'C', (%si)
    jne execute_check_mkdir
    cmpb $'D', 1(%si)
    jne execute_check_mkdir
    cmpb $' ', 2(%si)
    je execute_change_directory
execute_check_mkdir:
    movw $input_buffer+2, %si
    cmpb $'M', (%si)
    jne execute_check_rmdir
    cmpb $'D', 1(%si)
    jne execute_check_rmdir
    cmpb $' ', 2(%si)
    je execute_make_directory
execute_check_rmdir:
    movw $input_buffer+2, %si
    cmpb $'R', (%si)
    jne execute_check_delete
    cmpb $'D', 1(%si)
    jne execute_check_delete
    cmpb $' ', 2(%si)
    je execute_remove_directory
execute_check_delete:
    movw $input_buffer+2, %si
    cmpb $'D', (%si)
    jne execute_check_rename
    cmpb $'E', 1(%si)
    jne execute_check_rename
    cmpb $'L', 2(%si)
    jne execute_check_rename
    cmpb $' ', 3(%si)
    je execute_delete_file
execute_check_rename:
    movw $input_buffer+2, %si
    cmpb $'C', (%si)
    jne execute_check_rename_command
    cmpb $'O', 1(%si)
    jne execute_check_rename_command
    cmpb $'P', 2(%si)
    jne execute_check_rename_command
    cmpb $'Y', 3(%si)
    jne execute_check_rename_command
    cmpb $' ', 4(%si)
    je execute_copy_file
execute_check_rename_command:
    movw $input_buffer+2, %si
    cmpb $'R', (%si)
    jne execute_check_external
    cmpb $'E', 1(%si)
    jne execute_check_external
    cmpb $'N', 2(%si)
    jne execute_check_external
    cmpb $' ', 3(%si)
    je execute_rename
execute_check_external:
    call execute_external_command
    jnc execute_done
    movw $unknown_message, %dx
    call print_dos_string
    jmp execute_done

execute_help:
    movw $help_message, %dx
    call print_dos_string
    jmp execute_done
execute_version:
    movb $0x30, %ah
    int $0x21
    movw $version_message, %dx
    call print_dos_string
    jmp execute_done
execute_memory:
    movw $memory_message, %dx
    call print_dos_string
    int $0x12
    call print_unsigned
    movw $memory_suffix, %dx
    call print_dos_string
    jmp execute_done
execute_clear:
    movw $0x0600, %ax
    movb $0x07, %bh
    xorw %cx, %cx
    movw $0x184F, %dx
    int $0x10
    movw $0x0200, %ax
    xorw %bx, %bx
    xorw %dx, %dx
    int $0x10
    jmp execute_done
execute_echo:
    movw $input_buffer+7, %si
    movb input_buffer+1, %cl
    xorb %ch, %ch
    subw $5, %cx
    jbe execute_echo_newline
execute_echo_next:
    lodsb
    call put_character
    loop execute_echo_next
execute_echo_newline:
    movw $newline, %dx
    call print_dos_string
    jmp execute_done
execute_directory:
    cmpb $3, input_buffer+1
    je execute_directory_all
    movw $input_buffer+6, %si
    call shell_parse_wildcard
    jc execute_directory_usage
    call list_directory
    jmp execute_done
execute_directory_all:
    movw $wildcard_pattern, %di
    movw $11, %cx
    movb $'?', %al
    rep stosb
    call list_directory
    jmp execute_done
execute_directory_usage:
    movw $wildcard_usage_message, %dx
    call print_dos_string
    jmp execute_done
execute_type:
    call type_file
    jmp execute_done
execute_call:
    movb input_buffer+1, %al
    cmpb $6, %al
    jb execute_call_usage
    subb $5, %al
    movb %al, call_line_length
    movw $input_buffer+7, %si
    cmpb $0x0D, (%si)
    je execute_call_usage
    movw $input_buffer+2, %di
    movb call_line_length, %cl
    xorb %ch, %ch
    cld
    rep movsb
    movb call_line_length, %al
    movb %al, input_buffer+1
    xorw %bx, %bx
    movb %al, %bl
    movb $0x0D, input_buffer+2(%bx)
    call execute_command_dispatch
    jmp execute_done
execute_call_usage:
    movw $call_usage_message, %dx
    call print_dos_string
    jmp execute_done
execute_shift:
    cmpb $0, batch_active
    je execute_shift_outside_batch
    call batch_shift_arguments
    jmp execute_done
execute_shift_outside_batch:
    movw $shift_error_message, %dx
    call print_dos_string
    jmp execute_done
execute_change_directory:
    movw $input_buffer+5, %si
    call shell_parse_single_path
    jc execute_path_usage
    movw $0x3B00, %ax
    int $0x21
    jc execute_path_error
    jmp execute_done
execute_make_directory:
    movw $input_buffer+5, %si
    call shell_parse_single_path
    jc execute_path_usage
    movw $0x3900, %ax
    int $0x21
    jc execute_path_error
    jmp execute_done
execute_remove_directory:
    movw $input_buffer+5, %si
    call shell_parse_single_path
    jc execute_path_usage
    movw $0x3A00, %ax
    int $0x21
    jc execute_path_error
    jmp execute_done
execute_delete_file:
    movw $input_buffer+6, %si
    call shell_parse_single_path
    jc execute_path_usage
    movw $0x4100, %ax
    int $0x21
    jc execute_path_error
    jmp execute_done
execute_copy_file:
    movw $input_buffer+7, %si
    movw %si, %dx
    movw $80, %cx
execute_copy_source_next:
    lodsb
    cmpb $' ', %al
    je execute_copy_source_done
    cmpb $0x0D, %al
    je execute_copy_usage
    loop execute_copy_source_next
    jmp execute_copy_usage
execute_copy_source_done:
    movb $0, -1(%si)
execute_copy_skip_spaces:
    testw %cx, %cx
    jz execute_copy_usage
    cmpb $' ', (%si)
    jne execute_copy_destination_start
    incw %si
    decw %cx
    jmp execute_copy_skip_spaces
execute_copy_destination_start:
    cmpb $0x0D, (%si)
    je execute_copy_usage
    movw %si, %di
execute_copy_destination_next:
    lodsb
    cmpb $0x0D, %al
    je execute_copy_arguments_ready
    cmpb $' ', %al
    je execute_copy_usage
    loop execute_copy_destination_next
    jmp execute_copy_usage
execute_copy_arguments_ready:
    movb $0, -1(%si)
    movw %di, shell_copy_destination_offset
    movw %dx, shell_copy_source_offset
    movw $0, shell_copy_source_handle
    movw $0, shell_copy_destination_handle
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw shell_copy_source_offset, %dx
    movw $0x3D00, %ax
    int $0x21
    jc execute_copy_source_error
    movw %ax, shell_copy_source_handle
    movw shell_copy_destination_offset, %dx
    movw $0x3D00, %ax
    int $0x21
    jnc execute_copy_destination_exists
    cmpw $2, %ax
    jne execute_copy_error
    movw shell_copy_destination_offset, %dx
    xorw %cx, %cx
    movw $0x3C00, %ax
    int $0x21
    jc execute_copy_error
    movw %ax, shell_copy_destination_handle
execute_copy_read:
    movw shell_copy_source_handle, %bx
    movw $shell_copy_buffer, %dx
    movw $512, %cx
    movb $0x3F, %ah
    int $0x21
    jc execute_copy_error
    testw %ax, %ax
    jz execute_copy_close
    movw %ax, shell_copy_count
    movw shell_copy_destination_handle, %bx
    movw $shell_copy_buffer, %dx
    movw shell_copy_count, %cx
    movb $0x40, %ah
    int $0x21
    jc execute_copy_error
    cmpw shell_copy_count, %ax
    jne execute_copy_error
    jmp execute_copy_read
execute_copy_close:
    movw shell_copy_destination_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jc execute_copy_error
    movw $0, shell_copy_destination_handle
    movw shell_copy_source_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jc execute_copy_error
    movw $0, shell_copy_source_handle
    movw $copy_success_message, %dx
    call print_dos_string
    jmp execute_done
execute_copy_destination_exists:
    movw %ax, %bx
    movb $0x3E, %ah
    int $0x21
    jc execute_copy_error
    movw shell_copy_source_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $0, shell_copy_source_handle
    movw $copy_exists_message, %dx
    call print_dos_string
    jmp execute_done
execute_copy_source_error:
    movw $copy_source_error_message, %dx
    call print_dos_string
    jmp execute_done
execute_copy_usage:
    movw $copy_usage_message, %dx
    call print_dos_string
    jmp execute_done
execute_copy_error:
    movw shell_copy_destination_handle, %bx
    testw %bx, %bx
    jz execute_copy_close_source_error
    movb $0x3E, %ah
    int $0x21
    movw $0, shell_copy_destination_handle
execute_copy_close_source_error:
    movw shell_copy_source_handle, %bx
    testw %bx, %bx
    jz execute_copy_report_error
    movb $0x3E, %ah
    int $0x21
    movw $0, shell_copy_source_handle
execute_copy_report_error:
    movw $copy_error_message, %dx
    call print_dos_string
    jmp execute_done
execute_rename:
    movw $80, %cx
    movw $input_buffer+6, %si
    movw %si, %dx
execute_rename_old_next:
    testw %cx, %cx
    jz execute_rename_usage
    lodsb
    decw %cx
    cmpb $' ', %al
    je execute_rename_old_done
    cmpb $0x0D, %al
    je execute_rename_usage
    jmp execute_rename_old_next
execute_rename_old_done:
    movb $0, -1(%si)
execute_rename_skip_spaces:
    testw %cx, %cx
    jz execute_rename_usage
    cmpb $' ', (%si)
    jne execute_rename_new_start
    incw %si
    decw %cx
    jmp execute_rename_skip_spaces
execute_rename_new_start:
    cmpb $0x0D, (%si)
    je execute_rename_usage
    movw %si, %di
execute_rename_new_next:
    testw %cx, %cx
    jz execute_rename_usage
    lodsb
    decw %cx
    cmpb $0x0D, %al
    je execute_rename_call
    cmpb $' ', %al
    je execute_rename_usage
    jmp execute_rename_new_next
execute_rename_call:
    movb $0, -1(%si)
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw $0x5600, %ax
    int $0x21
    jnc execute_rename_success
    cmpw $2, %ax
    je execute_rename_missing
    cmpw $5, %ax
    je execute_rename_exists
    cmpw $123, %ax
    je execute_rename_bad_name
    movw $rename_disk_error_message, %dx
    jmp execute_rename_print_error
execute_rename_usage:
    movw $rename_usage_message, %dx
    jmp execute_rename_print_error
execute_rename_missing:
    movw $rename_missing_message, %dx
    jmp execute_rename_print_error
execute_rename_exists:
    movw $rename_exists_message, %dx
    jmp execute_rename_print_error
execute_rename_bad_name:
    movw $bad_filename_message, %dx
execute_rename_print_error:
    call print_dos_string
    jmp execute_done
execute_rename_success:
    movw $rename_success_message, %dx
    call print_dos_string
    jmp execute_done
execute_path_usage:
    movb $0, path_value
    movw $path_command_usage_message, %dx
    call print_dos_string
    jmp execute_done
execute_path_error:
    movw $path_operation_error_message, %dx
    call print_dos_string
    jmp execute_done
execute_path:
    cmpb $0x0D, input_buffer+6
    je execute_path_display
    cmpb $' ', input_buffer+6
    je execute_path_set
    cmpb $'=', input_buffer+6
    jne execute_path_command_usage
execute_path_set:
    movb $0, path_value
    movw $input_buffer+7, %si
    movw $path_value, %di
    movw $63, %cx
execute_path_copy:
    lodsb
    cmpb $0x0D, %al
    je execute_path_set_done
    cmpb $' ', %al
    je execute_path_command_usage
    testw %cx, %cx
    jz execute_path_command_usage
    stosb
    decw %cx
    jmp execute_path_copy
execute_path_set_done:
    movb $0, (%di)
    cmpb $';', path_value
    jne execute_path_done
    cmpb $0, path_value+1
    jne execute_path_done
    movb $0, path_value
execute_path_done:
    jmp execute_done
execute_path_display:
    movw $path_header_message, %dx
    call print_dos_string
    movw $path_value, %si
execute_path_display_next:
    lodsb
    testb %al, %al
    jz execute_path_display_done
    call put_character
    jmp execute_path_display_next
execute_path_display_done:
    movw $newline, %dx
    call print_dos_string
    jmp execute_done
execute_path_command_usage:
    movb $0, path_value
    movw $path_command_usage_message, %dx
    call print_dos_string
execute_done:
    ret

shell_parse_wildcard:
    pushw %ax
    pushw %cx
    pushw %di
    movw $wildcard_pattern, %di
    movw $11, %cx
    movb $' ', %al
    rep stosb
    movw $wildcard_pattern, %di
    movb $0, wildcard_extension_mode
    movb $0, wildcard_base_count
    movb $0, wildcard_extension_count
shell_parse_wildcard_next:
    lodsb
    cmpb $0x0D, %al
    je shell_parse_wildcard_done
    cmpb $'.', %al
    je shell_parse_wildcard_dot
    cmpb $'*', %al
    je shell_parse_wildcard_star
    cmpb $'?', %al
    je shell_parse_wildcard_store
    cmpb $0, wildcard_extension_mode
    jne shell_parse_wildcard_store
    cmpw $(wildcard_pattern+8), %di
    jae shell_parse_wildcard_invalid
    jmp shell_parse_wildcard_store
shell_parse_wildcard_dot:
    cmpb $0, wildcard_extension_mode
    jne shell_parse_wildcard_invalid
    cmpb $0, wildcard_base_count
    je shell_parse_wildcard_invalid
    movb $1, wildcard_extension_mode
    movw $(wildcard_pattern+8), %di
    jmp shell_parse_wildcard_next
shell_parse_wildcard_store:
    cmpb $0, wildcard_extension_mode
    jne shell_parse_wildcard_store_extension
    cmpw $(wildcard_pattern+8), %di
    jae shell_parse_wildcard_invalid
    stosb
    incb wildcard_base_count
    jmp shell_parse_wildcard_next
shell_parse_wildcard_store_extension:
    cmpw $(wildcard_pattern+11), %di
    jae shell_parse_wildcard_invalid
    stosb
    incb wildcard_extension_count
    jmp shell_parse_wildcard_next
shell_parse_wildcard_star:
    cmpb $0, wildcard_extension_mode
    jne shell_parse_wildcard_star_extension
shell_parse_wildcard_star_base_fill:
    cmpw $(wildcard_pattern+8), %di
    jae shell_parse_wildcard_star_base_skip
    movb $'?', (%di)
    incw %di
    incb wildcard_base_count
    jmp shell_parse_wildcard_star_base_fill
shell_parse_wildcard_star_base_skip:
    lodsb
    cmpb $0x0D, %al
    je shell_parse_wildcard_star_all_extensions
    cmpb $'.', %al
    je shell_parse_wildcard_star_dot
    jmp shell_parse_wildcard_star_base_skip
shell_parse_wildcard_star_all_extensions:
    movb $1, wildcard_extension_mode
    movw $(wildcard_pattern+8), %di
    movb $'?', (%di)
    movb $'?', 1(%di)
    movb $'?', 2(%di)
    movb $3, wildcard_extension_count
    jmp shell_parse_wildcard_done
shell_parse_wildcard_star_dot:
    movb $1, wildcard_extension_mode
    movw $(wildcard_pattern+8), %di
    jmp shell_parse_wildcard_next
shell_parse_wildcard_star_extension:
    cmpw $(wildcard_pattern+11), %di
    jae shell_parse_wildcard_star_extension_skip
    movb $'?', (%di)
    incw %di
    incb wildcard_extension_count
    jmp shell_parse_wildcard_star_extension
shell_parse_wildcard_star_extension_skip:
    lodsb
    cmpb $0x0D, %al
    jne shell_parse_wildcard_star_extension_skip
shell_parse_wildcard_done:
    cmpb $0, wildcard_base_count
    je shell_parse_wildcard_invalid
    cmpb $0, wildcard_extension_mode
    je shell_parse_wildcard_valid
    cmpb $0, wildcard_extension_count
    je shell_parse_wildcard_invalid
shell_parse_wildcard_valid:
    popw %di
    popw %cx
    popw %ax
    clc
    ret
shell_parse_wildcard_invalid:
    popw %di
    popw %cx
    popw %ax
    stc
    ret

shell_parse_redirection:
    movw $0, redirect_handle
    movb $0, redirect_active
    movb $0, redirect_error
    movw $input_buffer+2, %si
    xorw %cx, %cx
    movb input_buffer+1, %cl
    xorw %bx, %bx
shell_parse_redirection_scan:
    jcxz shell_parse_redirection_none
    lodsb
    cmpb $'>', %al
    je shell_parse_redirection_found
    incw %bx
    loop shell_parse_redirection_scan
shell_parse_redirection_none:
    clc
    ret
shell_parse_redirection_found:
shell_parse_redirection_trim:
    testw %bx, %bx
    jz shell_parse_redirection_trim_done
    cmpb $' ', input_buffer+1(%bx)
    jne shell_parse_redirection_trim_done
    decw %bx
    jmp shell_parse_redirection_trim
shell_parse_redirection_trim_done:
    movb %bl, input_buffer+1
    movb $0x0D, input_buffer+2(%bx)
shell_parse_redirection_skip_spaces:
    cmpb $' ', (%si)
    jne shell_parse_redirection_name_start
    incw %si
    jmp shell_parse_redirection_skip_spaces
shell_parse_redirection_name_start:
    cmpb $0x0D, (%si)
    je shell_parse_redirection_invalid
    movw $redirect_filename, %di
    xorw %bx, %bx
shell_parse_redirection_name_next:
    lodsb
    cmpb $0x0D, %al
    je shell_parse_redirection_name_done
    cmpb $' ', %al
    je shell_parse_redirection_name_done
    cmpb $'>', %al
    je shell_parse_redirection_invalid
    cmpw $12, %bx
    jae shell_parse_redirection_invalid
    stosb
    incw %bx
    jmp shell_parse_redirection_name_next
shell_parse_redirection_name_done:
    testw %bx, %bx
    jz shell_parse_redirection_invalid
    movb $0, (%di)
    cmpb $0x0D, %al
    je shell_parse_redirection_open
shell_parse_redirection_trailing_spaces:
    cmpb $' ', (%si)
    jne shell_parse_redirection_check_end
    incw %si
    jmp shell_parse_redirection_trailing_spaces
shell_parse_redirection_check_end:
    cmpb $0x0D, (%si)
    jne shell_parse_redirection_invalid
shell_parse_redirection_open:
    xorw %ax, %ax
    movw %ax, %ds
    movw $redirect_filename, %dx
    movw $0, %cx
    movw $0x3C00, %ax
    int $0x21
    jc shell_parse_redirection_invalid
    movw %ax, redirect_handle
    movb $1, redirect_active
    clc
    ret
shell_parse_redirection_invalid:
    stc
    ret

shell_finish_redirection:
    cmpb $0, redirect_active
    je shell_finish_redirection_done
    movw redirect_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $0, redirect_handle
    movb $0, redirect_active
    jc shell_finish_redirection_close_error
    cmpb $0, redirect_error
    jne shell_finish_redirection_write_error
    ret
shell_finish_redirection_close_error:
    movw $redirect_close_error_message, %dx
    call print_dos_string
    ret
shell_finish_redirection_write_error:
    movw $redirect_write_error_message, %dx
    call print_dos_string
shell_finish_redirection_done:
    ret

batch_read_next:
    movb $0, input_buffer+1
    movb $0, batch_overflow
batch_read_character:
    movw batch_handle, %bx
    movw $batch_character, %dx
    movw $1, %cx
    movb $0x3F, %ah
    int $0x21
    jc batch_read_error
    testw %ax, %ax
    jz batch_end_of_file
    movb batch_character, %al
    cmpb $0x1A, %al
    je batch_end_of_file
    cmpb $0x0A, %al
    je batch_read_character
    cmpb $0x0D, %al
    je batch_line_ready
    cmpb $0, batch_overflow
    jne batch_read_character
    cmpb $79, input_buffer+1
    jae batch_mark_overflow
    xorw %bx, %bx
    movb input_buffer+1, %bl
    movb %al, input_buffer+2(%bx)
    incb input_buffer+1
    jmp batch_read_character
batch_mark_overflow:
    movb $1, batch_overflow
    jmp batch_read_character
batch_line_ready:
    cmpb $0, batch_overflow
    jne batch_line_too_long
    cmpb $0, input_buffer+1
    je batch_read_next
    xorw %bx, %bx
    movb input_buffer+1, %bl
    movb $0x0D, input_buffer+2(%bx)
    call batch_expand_parameters
    jc batch_line_too_long
    call uppercase_input
    call execute_command
    jmp batch_read_next
batch_line_too_long:
    movw $batch_line_too_long_message, %dx
    call print_dos_string
    jmp batch_read_next
batch_end_of_file:
    cmpb $0, input_buffer+1
    je batch_close_file
    cmpb $0, batch_overflow
    jne batch_line_too_long
    xorw %bx, %bx
    movb input_buffer+1, %bl
    movb $0x0D, input_buffer+2(%bx)
    call batch_expand_parameters
    jc batch_line_too_long
    call uppercase_input
    call execute_command
    jmp batch_read_next
batch_read_error:
    movw $batch_read_error_message, %dx
    call print_dos_string
batch_close_file:
    movw batch_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $0, batch_handle
    jc batch_close_error
batch_close_complete:
    cmpb $1, batch_depth
    ja batch_return_to_parent
    movb $0, batch_depth
    movb $0, batch_active
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0xC000, %sp
    jmp shell_loop
batch_close_error:
    movw $batch_close_error_message, %dx
    call print_dos_string
    jmp batch_close_complete
batch_return_to_parent:
    decb batch_depth
    xorw %bx, %bx
    movb batch_depth, %bl
    decw %bx
    shlw $1, %bx
    movw batch_stack(%bx), %ax
    movw %ax, batch_handle
    jmp batch_read_next

batch_shift_arguments:
    pushw %ax
    pushw %bx
    pushw %si
    pushw %di
    xorw %ax, %ax
    movb batch_depth, %al
    decw %ax
    movw %ax, %bx
    shlw $4, %bx
    movw %bx, %di
    shlw $2, %di
    addw %di, %bx
    addw $batch_arguments, %bx
    movw %bx, %si
batch_shift_skip_leading_spaces:
    cmpb $' ', (%si)
    jne batch_shift_skip_first_argument
    incw %si
    jmp batch_shift_skip_leading_spaces
batch_shift_skip_first_argument:
    cmpb $0, (%si)
    je batch_shift_arguments_done
    cmpb $' ', (%si)
    je batch_shift_skip_trailing_spaces
    incw %si
    jmp batch_shift_skip_first_argument
batch_shift_skip_trailing_spaces:
    cmpb $' ', (%si)
    jne batch_shift_copy_remaining
    incw %si
    jmp batch_shift_skip_trailing_spaces
batch_shift_copy_remaining:
    movw %bx, %di
batch_shift_copy_next:
    lodsb
    stosb
    testb %al, %al
    jnz batch_shift_copy_next
batch_shift_arguments_done:
    popw %di
    popw %si
    popw %bx
    popw %ax
    ret

batch_capture_arguments:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %si
    pushw %di
    xorw %ax, %ax
    movb batch_depth, %al
    decw %ax
    movw %ax, %bx
    shlw $4, %bx
    movw %bx, %di
    shlw $2, %di
    addw %di, %bx
    addw $batch_arguments, %bx
    movw %bx, %di
    movw com_tail_offset, %si
    movb com_tail_length, %cl
    xorb %ch, %ch
    jcxz batch_capture_arguments_empty
    incw %si
    decw %cx
    rep movsb
batch_capture_arguments_empty:
    movb $0, (%di)
    popw %di
    popw %si
    popw %cx
    popw %bx
    popw %ax
    ret

batch_expand_parameters:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    xorw %ax, %ax
    movb batch_depth, %al
    decw %ax
    movw %ax, %bx
    shlw $4, %bx
    movw %bx, %dx
    shlw $2, %dx
    addw %dx, %bx
    addw $batch_arguments, %bx
    movw %bx, batch_argument_frame
    movw $input_buffer+2, %si
    movw $batch_expand_buffer, %di
    xorw %cx, %cx
    movb input_buffer+1, %cl
    movw %cx, batch_expand_remaining
batch_expand_next:
    cmpw $0, batch_expand_remaining
    je batch_expand_complete
    lodsb
    cmpb $'%', %al
    jne batch_expand_append
    cmpw $1, batch_expand_remaining
    jbe batch_expand_append
    movb (%si), %al
    cmpb $'%', %al
    je batch_expand_escape
    cmpb $'1', %al
    jb batch_expand_literal_percent
    cmpb $'9', %al
    ja batch_expand_literal_percent
    subb $'0', %al
    xorb %ch, %ch
    movb %al, %cl
    incw %si
    subw $2, batch_expand_remaining
    movw batch_argument_frame, %bx
batch_expand_find_argument:
    cmpb $' ', (%bx)
    jne batch_expand_argument_start
    incw %bx
    jmp batch_expand_find_argument
batch_expand_argument_start:
    cmpb $0, (%bx)
    je batch_expand_next
    decb %cl
    jz batch_expand_copy_argument
batch_expand_skip_argument:
    cmpb $0, (%bx)
    je batch_expand_next
    cmpb $' ', (%bx)
    je batch_expand_find_argument
    incw %bx
    jmp batch_expand_skip_argument
batch_expand_copy_argument:
    movb (%bx), %al
    cmpb $0, %al
    je batch_expand_next
    cmpb $' ', %al
    je batch_expand_next
    cmpw $(batch_expand_buffer+79), %di
    jae batch_expand_overflow
    stosb
    incw %bx
    jmp batch_expand_copy_argument
batch_expand_escape:
    incw %si
    subw $2, batch_expand_remaining
    movb $'%', %al
    jmp batch_expand_append
batch_expand_literal_percent:
    decw batch_expand_remaining
    movb $'%', %al
batch_expand_append:
    cmpw $(batch_expand_buffer+79), %di
    jae batch_expand_overflow
    stosb
    decw batch_expand_remaining
    jmp batch_expand_next
batch_expand_complete:
    movw %di, %bx
    subw $batch_expand_buffer, %bx
    movw %bx, %cx
    movb %bl, input_buffer+1
    movw $batch_expand_buffer, %si
    movw $input_buffer+2, %di
    cld
    rep movsb
    xorw %bx, %bx
    movb input_buffer+1, %bl
    movb $0x0D, input_buffer+2(%bx)
    clc
    jmp batch_expand_done
batch_expand_overflow:
    stc
batch_expand_done:
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

shell_parse_single_path:
    movw %si, %dx
    movw $80, %cx
    cmpb $0x0D, (%si)
    je shell_parse_single_path_invalid
shell_parse_single_path_next:
    lodsb
    cmpb $0x0D, %al
    je shell_parse_single_path_done
    cmpb $' ', %al
    je shell_parse_single_path_invalid
    loop shell_parse_single_path_next
shell_parse_single_path_invalid:
    stc
    ret
shell_parse_single_path_done:
    movb $0, -1(%si)
    clc
    ret

compare_command:
    pushw %si
    pushw %di
    pushw %cx
    movb input_buffer+1, %cl
    xorb %ch, %ch
compare_command_loop:
    jcxz compare_command_end
    movb (%si), %al
    cmpb (%di), %al
    jne compare_command_not_equal
    incw %si
    incw %di
    loop compare_command_loop
compare_command_end:
    cmpb $0, (%di)
    je compare_command_equal
compare_command_not_equal:
    popw %cx
    popw %di
    popw %si
    movw $FAT_FIRST_SECTOR, %ax
    ret
compare_command_equal:
    popw %cx
    popw %di
    popw %si
    xorw %ax, %ax
    ret

compare_prefix:
    pushw %si
    pushw %di
    pushw %cx
    cmpb $5, input_buffer+1
    jb compare_prefix_not_equal
    movw $4, %cx
compare_prefix_loop:
    movb (%si), %al
    cmpb (%di), %al
    jne compare_prefix_not_equal
    incw %si
    incw %di
    loop compare_prefix_loop
    cmpb $' ', (%si)
    je compare_prefix_equal
compare_prefix_not_equal:
    popw %cx
    popw %di
    popw %si
    movw $FAT_FIRST_SECTOR, %ax
    ret
compare_prefix_equal:
    popw %cx
    popw %di
    popw %si
    xorw %ax, %ax
    ret

print_unsigned:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    movw $10, %bx
    xorw %cx, %cx
print_unsigned_divide:
    xorw %dx, %dx
    divw %bx
    pushw %dx
    incw %cx
    testw %ax, %ax
    jnz print_unsigned_divide
print_unsigned_digit:
    popw %ax
    addb $'0', %al
    call put_character
    loop print_unsigned_digit
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

print_unsigned32:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    movw $10, %bx
    xorw %cx, %cx
print_unsigned32_divide:
    movw number_high, %ax
    xorw %dx, %dx
    divw %bx
    movw %ax, number_high
    movw number_low, %ax
    divw %bx
    movw %ax, number_low
    pushw %dx
    incw %cx
    cmpw $0, number_high
    jne print_unsigned32_divide
    cmpw $0, number_low
    jne print_unsigned32_divide
print_unsigned32_digit:
    popw %ax
    addb $'0', %al
    call put_character
    loop print_unsigned32_digit
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

print_dos_string:
    movb $0x09, %ah
    int $0x21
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
    movw $SECTOR_BUFFER, %bx
    xorw %ax, %ax
    movw %ax, %es
    movb $0x02, %ah
    movb $1, %al
    movb %cs:data_drive, %dl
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

disk_write_sector:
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
    movw $SECTOR_BUFFER, %bx
    xorw %ax, %ax
    movw %ax, %es
    movb $0x03, %ah
    movb $1, %al
    movb %cs:data_drive, %dl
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

save_sector_range:
    pushw %bx
    pushw %bp
    movw %ax, %bp
    movw %cx, %bx
save_sector_range_next:
    pushw %bx
    movw $SECTOR_BUFFER, %di
    movw $256, %cx
    cld
    rep movsw
    movw %bp, %ax
    call disk_write_sector
    jc save_sector_range_failed
    incw %bp
    popw %bx
    decw %bx
    jnz save_sector_range_next
    clc
    jmp save_sector_range_done
save_sector_range_failed:
    popw %bx
    stc
save_sector_range_done:
    popw %bp
    popw %bx
    ret

save_fat:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    movw $FAT_BUFFER, %si
    movw $FAT_FIRST_SECTOR, %ax
    movw $FAT_SECTOR_COUNT, %cx
    call save_sector_range
    jc save_fat_failed
    movw $FAT_BUFFER, %si
    movw $(FAT_FIRST_SECTOR + FAT_SECTOR_COUNT), %ax
    movw $FAT_SECTOR_COUNT, %cx
    call save_sector_range
    jc save_fat_failed
    clc
    jmp save_fat_done
save_fat_failed:
    stc
save_fat_done:
    popw %bp
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

save_root:
    pushw %ax
    pushw %cx
    pushw %si
    movw $ROOT_BUFFER, %si
    movw $ROOT_FIRST_SECTOR, %ax
    movw $ROOT_SECTOR_COUNT, %cx
    call save_sector_range
    popw %si
    popw %cx
    popw %ax
    ret

fat_set_entry:
    pushw %ax
    pushw %bx
    pushw %cx
    movw %ax, %bx
    movw %ax, %cx
    shrw $1, %bx
    addw %cx, %bx
    movw FAT_BUFFER(%bx), %cx
    testw $1, %ax
    jnz fat_set_entry_odd
    andw $0xF000, %cx
    andw $0x0FFF, %dx
    orw %dx, %cx
    jmp fat_set_entry_store
fat_set_entry_odd:
    andw $0x000F, %cx
    andw $0x0FFF, %dx
    shlw $4, %dx
    orw %dx, %cx
fat_set_entry_store:
    movw %cx, FAT_BUFFER(%bx)
    popw %cx
    popw %bx
    popw %ax
    ret

find_free_cluster:
    movw $2, fs_scan_cluster
find_free_cluster_next:
    movw fs_scan_cluster, %ax
    cmpw $2842, %ax
    jae find_free_cluster_failed
    call fat_next_cluster
    testw %ax, %ax
    jz find_free_cluster_found
    incw fs_scan_cluster
    jmp find_free_cluster_next
find_free_cluster_found:
    movw fs_scan_cluster, %ax
    clc
    ret
find_free_cluster_failed:
    xorw %ax, %ax
    stc
    ret

zero_cluster:
    pushw %ax
    pushw %cx
    pushw %di
    movw $SECTOR_BUFFER, %di
    xorw %ax, %ax
    movw $256, %cx
    cld
    rep stosw
    popw %di
    popw %cx
    popw %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_write_sector
    ret

allocate_cluster:
    call find_free_cluster
    jc allocate_cluster_done
    movw %ax, fs_allocated_cluster
    movw $0x0FFF, %dx
    call fat_set_entry
    movw fs_allocated_cluster, %ax
    call zero_cluster
    jnc allocate_cluster_ready
    movw fs_allocated_cluster, %ax
    xorw %dx, %dx
    call fat_set_entry
    stc
    ret
allocate_cluster_ready:
    movw fs_allocated_cluster, %ax
    clc
allocate_cluster_done:
    ret

free_cluster_chain:
    movw %ax, fs_free_cluster
    movw $2840, fs_cluster_limit
free_cluster_chain_next:
    cmpw $0, fs_free_cluster
    je free_cluster_chain_done
    cmpw $2, fs_free_cluster
    jb free_cluster_chain_invalid
    cmpw $2842, fs_free_cluster
    jae free_cluster_chain_invalid
    cmpw $0, fs_cluster_limit
    je free_cluster_chain_invalid
    decw fs_cluster_limit
    movw fs_free_cluster, %ax
    call fat_next_cluster
    movw %ax, fs_next_cluster
    movw fs_free_cluster, %ax
    xorw %dx, %dx
    call fat_set_entry
    movw fs_next_cluster, %ax
    cmpw $0x0FF8, %ax
    jae free_cluster_chain_done
    cmpw $2, %ax
    jb free_cluster_chain_invalid
    cmpw $2842, %ax
    jae free_cluster_chain_invalid
    movw %ax, fs_free_cluster
    jmp free_cluster_chain_next
free_cluster_chain_done:
    clc
    ret
free_cluster_chain_invalid:
    stc
    ret

load_fat:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    pushw %bp
    movb $0, fat_loaded
    movw $FAT_FIRST_SECTOR, %ax
    movw $FAT_BUFFER, %di
    movw $FAT_SECTOR_COUNT, %bp
load_fat_next:
    pushw %ax
    pushw %di
    pushw %bp
    call disk_read_sector
    jc load_fat_failed_read
    popw %bp
    popw %di
    popw %ax
    movw $SECTOR_BUFFER, %si
    movw $256, %cx
    cld
    rep movsw
    incw %ax
    decw %bp
    jnz load_fat_next
    movb $1, fat_loaded
    clc
    jmp load_fat_done
load_fat_failed_read:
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
    call disk_read_sector
    jc load_root_failed_read
    popw %bp
    popw %di
    popw %ax
    movw $SECTOR_BUFFER, %si
    movw $256, %cx
    cld
    rep movsw
    incw %ax
    decw %bp
    jnz load_root_next
    clc
    jmp load_root_done
load_root_failed_read:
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

parse_filename:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %di
    movw $requested_name, %di
    movw $11, %cx
    movb $' ', %al
    cld
    rep stosb
    movb $0, filename_base_count
    movb $0, filename_extension_count
    movb $0, filename_extension_mode
    movw $input_buffer+7, %si
    movb input_buffer+1, %cl
    subb $5, %cl
    xorb %ch, %ch
    jcxz parse_filename_invalid
parse_filename_next:
    lodsb
    cmpb $'.', %al
    je parse_filename_dot
    cmpb $' ', %al
    je parse_filename_invalid
    cmpb $0, filename_extension_mode
    jne parse_filename_extension
    cmpb $8, filename_base_count
    jae parse_filename_invalid
    xorw %bx, %bx
    movb filename_base_count, %bl
    movb %al, requested_name(%bx)
    incb filename_base_count
    loop parse_filename_next
    jmp parse_filename_valid
parse_filename_extension:
    cmpb $3, filename_extension_count
    jae parse_filename_invalid
    xorw %bx, %bx
    movb filename_extension_count, %bl
    addw $8, %bx
    movb %al, requested_name(%bx)
    incb filename_extension_count
    loop parse_filename_next
    jmp parse_filename_valid
parse_filename_dot:
    cmpb $0, filename_extension_mode
    jne parse_filename_invalid
    cmpb $0, filename_base_count
    je parse_filename_invalid
    movb $1, filename_extension_mode
    loop parse_filename_next
    jmp parse_filename_valid
parse_filename_valid:
    cmpb $0, filename_base_count
    je parse_filename_invalid
    cmpb $1, filename_extension_mode
    jne parse_filename_valid_name
    cmpb $0, filename_extension_count
    je parse_filename_invalid
parse_filename_valid_name:
    clc
    jmp parse_filename_done
parse_filename_invalid:
    stc
parse_filename_done:
    popw %di
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

load_directory:
    cmpw $0, api_directory_cluster
    je load_directory_root
    cmpb $0, fat_loaded
    jne load_directory_fat_ready
    call load_fat
    jc load_directory_done
load_directory_fat_ready:
    movw api_directory_cluster, %ax
    pushw %es
    xorw %ax, %ax
    movw %ax, %es
    movw api_directory_cluster, %ax
    movw %ax, api_directory_scan_cluster
    movw $ROOT_BUFFER, api_directory_buffer_offset
    movw $0, api_directory_entry_count
    movw $0, api_directory_cluster_count
load_directory_cluster:
    cmpw $14, api_directory_cluster_count
    jae load_directory_invalid_es
    movw api_directory_scan_cluster, %ax
    cmpw $2, %ax
    jb load_directory_invalid_es
    cmpw $2842, %ax
    jae load_directory_invalid_es
    movw api_directory_cluster_count, %bx
    shlw $1, %bx
    addw $api_directory_clusters, %bx
    movw api_directory_scan_cluster, %ax
    movw %ax, (%bx)
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc load_directory_failed_es
    movw $SECTOR_BUFFER, %si
    movw api_directory_buffer_offset, %di
    movw $256, %cx
    cld
    rep movsw
    addw $512, api_directory_buffer_offset
    addw $16, api_directory_entry_count
    incw api_directory_cluster_count
    movw api_directory_scan_cluster, %ax
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jae load_directory_chain_done_es
    movw %ax, api_directory_scan_cluster
    jmp load_directory_cluster
load_directory_chain_done_es:
    popw %es
    clc
    ret
load_directory_failed_es:
    popw %es
    stc
    ret
load_directory_invalid_es:
    popw %es
    stc
    ret
load_directory_root:
    call load_root
    jc load_directory_done
    movw $ROOT_ENTRY_COUNT, api_directory_entry_count
    movw $0, api_directory_cluster_count
    clc
load_directory_done:
    ret

load_current_directory:
    movw current_directory_cluster, %ax
    movw %ax, api_directory_cluster
    jmp load_directory

save_directory:
    cmpw $0, api_directory_cluster
    je save_root
    pushw %es
    xorw %ax, %ax
    movw %ax, %es
    movw $0, api_directory_save_index
    movw $ROOT_BUFFER, api_directory_buffer_offset
save_directory_cluster:
    movw api_directory_save_index, %ax
    cmpw api_directory_cluster_count, %ax
    jae save_directory_done_es
    shlw $1, %ax
    movw %ax, %bx
    addw $api_directory_clusters, %bx
    movw (%bx), %dx
    cmpw $2, %dx
    jb save_directory_invalid_es
    cmpw $2842, %dx
    jae save_directory_invalid_es
    movw api_directory_buffer_offset, %si
    movw $SECTOR_BUFFER, %di
    movw $256, %cx
    cld
    rep movsw
    movw %dx, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_write_sector
    jc save_directory_failed_es
    addw $512, api_directory_buffer_offset
    incw api_directory_save_index
    jmp save_directory_cluster
save_directory_done_es:
    popw %es
    clc
    ret
save_directory_failed_es:
    popw %es
    stc
    ret
save_directory_invalid_es:
    popw %es
    stc
    ret

save_current_directory:
    movw current_directory_cluster, %ax
    movw %ax, api_directory_cluster
    jmp save_directory

find_root_file:
    call load_current_directory
    jc find_root_file_done
    movw $ROOT_BUFFER, %si
    movw api_directory_entry_count, %cx
find_root_file_next:
    cmpb $0, (%si)
    je find_root_file_missing
    cmpb $0xE5, (%si)
    je find_root_file_skip
    movb 11(%si), %al
    testb $0x18, %al
    jnz find_root_file_skip
    pushw %si
    pushw %di
    pushw %cx
    movw $requested_name, %di
    movw $11, %cx
    repe cmpsb
    popw %cx
    popw %di
    popw %si
    je find_root_file_found
find_root_file_skip:
    addw $32, %si
    loop find_root_file_next
find_root_file_missing:
    stc
    ret
find_root_file_found:
    clc
find_root_file_done:
    ret

find_directory_entry:
    call load_current_directory
    jc find_directory_entry_done
    movw $ROOT_BUFFER, %si
    movw api_directory_entry_count, %cx
find_directory_entry_next:
    cmpb $0, (%si)
    je find_directory_entry_missing
    cmpb $0xE5, (%si)
    je find_directory_entry_skip
    testb $0x08, 11(%si)
    jnz find_directory_entry_skip
    pushw %si
    pushw %di
    pushw %cx
    movw $requested_name, %di
    movw $11, %cx
    repe cmpsb
    popw %cx
    popw %di
    popw %si
    je find_directory_entry_found
find_directory_entry_skip:
    addw $32, %si
    loop find_directory_entry_next
find_directory_entry_missing:
    stc
    ret
find_directory_entry_found:
    clc
find_directory_entry_done:
    ret

list_directory:
    call load_current_directory
    jc list_directory_error
    movw $directory_header, %dx
    call print_dos_string
    movw $ROOT_BUFFER, %si
    movw api_directory_entry_count, %cx
list_directory_next:
    cmpb $0, (%si)
    je list_directory_done
    cmpb $0xE5, (%si)
    je list_directory_skip
    cmpb $'.', (%si)
    je list_directory_skip
    movb 11(%si), %al
    testb $0x08, %al
    jnz list_directory_skip
    call wildcard_matches
    jc list_directory_skip
    pushw %cx
    call print_filename
    movw $two_spaces, %dx
    call print_dos_string
    testb $0x10, 11(%si)
    jnz list_directory_show_directory
    movw 28(%si), %ax
    movw %ax, number_low
    movw 30(%si), %ax
    movw %ax, number_high
    call print_unsigned32
    movw $bytes_suffix, %dx
    call print_dos_string
    jmp list_directory_row_done
list_directory_show_directory:
    movw $directory_suffix, %dx
    call print_dos_string
list_directory_row_done:
    popw %cx
list_directory_skip:
    addw $32, %si
    loop list_directory_next
list_directory_done:
    movw $newline, %dx
    call print_dos_string
    ret
list_directory_error:
    movw $disk_error_message, %dx
    call print_dos_string
    ret

wildcard_matches:
    pushw %ax
    pushw %cx
    pushw %di
    pushw %si
    movw $wildcard_pattern, %di
    movw $11, %cx
wildcard_matches_next:
    movb (%di), %al
    cmpb $'?', %al
    je wildcard_matches_advance
    cmpb (%si), %al
    jne wildcard_matches_no
wildcard_matches_advance:
    incw %di
    incw %si
    loop wildcard_matches_next
    popw %si
    popw %di
    popw %cx
    popw %ax
    clc
    ret
wildcard_matches_no:
    popw %si
    popw %di
    popw %cx
    popw %ax
    stc
    ret

print_filename:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %si
    movw %si, %bx
    movw $8, %cx
print_filename_base:
    movb (%si), %al
    cmpb $' ', %al
    je print_filename_extension_start
    call put_character
    incw %si
    loop print_filename_base
print_filename_extension_start:
    movw %bx, %si
    addw $8, %si
    cmpb $' ', (%si)
    je print_filename_done
    movb $'.', %al
    call put_character
    movw $3, %cx
print_filename_extension:
    movb (%si), %al
    cmpb $' ', %al
    je print_filename_done
    call put_character
    incw %si
    loop print_filename_extension
print_filename_done:
    popw %si
    popw %cx
    popw %bx
    popw %ax
    ret

fat_next_cluster:
    pushw %bx
    pushw %dx
    movw %ax, %bx
    movw %ax, %dx
    shrw $1, %bx
    addw %dx, %bx
    movw FAT_BUFFER(%bx), %ax
    testw $1, %dx
    jz fat_next_even
    shrw $4, %ax
    jmp fat_next_mask
fat_next_even:
    andw $0x0FFF, %ax
fat_next_mask:
    popw %dx
    popw %bx
    ret

type_file:
    call parse_filename
    jc type_file_bad_name
    call find_root_file
    jc type_file_not_found
    movw 26(%si), %ax
    movw %ax, file_cluster
    cmpw $0, 30(%si)
    jne type_file_too_large
    movw 28(%si), %ax
    movw %ax, file_bytes_left
    call load_fat
    jc type_file_disk_error
    movw $newline, %dx
    call print_dos_string
    movw $2847, %ax
    movw %ax, file_cluster_limit
type_file_cluster:
    cmpw $0, file_bytes_left
    je type_file_done
    cmpw $2, file_cluster
    jb type_file_bad_chain
    cmpw $2849, file_cluster
    jae type_file_bad_chain
    cmpw $0, file_cluster_limit
    je type_file_bad_chain
    decw file_cluster_limit
    movw file_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc type_file_disk_error
    movw file_bytes_left, %cx
    cmpw $512, %cx
    jbe type_file_chunk_ready
    movw $512, %cx
type_file_chunk_ready:
    subw %cx, file_bytes_left
    movw $SECTOR_BUFFER, %si
type_file_print_chunk:
    lodsb
    call put_character
    loop type_file_print_chunk
    cmpw $0, file_bytes_left
    je type_file_done
    movw file_cluster, %ax
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jae type_file_bad_chain
    cmpw $2, %ax
    jb type_file_bad_chain
    movw %ax, file_cluster
    jmp type_file_cluster
type_file_done:
    movw $newline, %dx
    call print_dos_string
    ret
type_file_bad_name:
    movw $bad_filename_message, %dx
    call print_dos_string
    ret
type_file_not_found:
    movw $file_not_found_message, %dx
    call print_dos_string
    ret
type_file_too_large:
    movw $file_too_large_message, %dx
    call print_dos_string
    ret
type_file_bad_chain:
    movw $bad_chain_message, %dx
    call print_dos_string
    ret
type_file_disk_error:
    movw $disk_error_message, %dx
    call print_dos_string
    ret

find_program_file:
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw $requested_name, %si
    movw $path_requested_name, %di
    movw $11, %cx
    cld
    rep movsb
    movw current_directory_cluster, %ax
    movw %ax, program_caller_directory
    call find_root_file
    jnc find_program_file_current
    movw program_caller_directory, %ax
    movw %ax, path_saved_directory
    movw $path_value, %si
find_program_file_next_path:
    cmpb $0, (%si)
    je find_program_file_restore_failed
    movw $path_component, %di
    movb $0, path_component_length
    movb $0, path_component_invalid
find_program_file_copy_component:
    lodsb
    cmpb $';', %al
    je find_program_file_component_separator
    cmpb $0, %al
    je find_program_file_component_final
    cmpb $12, path_component_length
    jae find_program_file_component_too_long
    stosb
    incb path_component_length
    jmp find_program_file_copy_component
find_program_file_component_too_long:
    movb $1, path_component_invalid
    jmp find_program_file_copy_component
find_program_file_component_separator:
    movb $0, (%di)
    movw %si, path_search_offset
    movb $0, path_search_final
    jmp find_program_file_try_component
find_program_file_component_final:
    movb $0, (%di)
    movw %si, path_search_offset
    movb $1, path_search_final
find_program_file_try_component:
    cmpb $0, path_component_length
    je find_program_file_next_component
    cmpb $0, path_component_invalid
    jne find_program_file_next_component
    movw path_saved_directory, %ax
    movw %ax, current_directory_cluster
    call load_current_directory
    jc find_program_file_restore_failed
    movw $path_component, %dx
    movw $0x3B00, %ax
    int $0x21
    pushf
    movw $path_requested_name, %si
    movw $requested_name, %di
    movw $11, %cx
    rep movsb
    popf
    jc find_program_file_next_component
    call find_root_file
    jc find_program_file_next_component
    movw current_directory_cluster, %ax
    movw %ax, program_search_directory
    xorw %ax, %ax
    movw %ax, %es
    movw $program_entry, %di
    movw $16, %cx
    cld
    rep movsw
    movw path_saved_directory, %ax
    movw %ax, current_directory_cluster
    call load_current_directory
    jc find_program_file_restore_failed
    movw $program_entry, %si
    clc
    ret
find_program_file_next_component:
    cmpb $1, path_search_final
    je find_program_file_restore_failed
    movw path_search_offset, %si
    jmp find_program_file_next_path
find_program_file_restore_failed:
    movw path_saved_directory, %ax
    movw %ax, current_directory_cluster
    call load_current_directory
    stc
    ret
find_program_file_current:
    movw program_caller_directory, %ax
    movw %ax, program_search_directory
    ret

execute_external_command:
    call parse_program_command
    jc execute_external_unrecognized
    cmpw $0x4142, requested_name+8
    jne execute_external_check_com
    cmpb $'T', requested_name+10
    je execute_external_find_batch
execute_external_check_com:
    cmpw $0x4F43, requested_name+8
    jne execute_external_check_exe
    cmpb $'M', requested_name+10
    jne execute_external_unsupported
    jmp execute_external_find_com
execute_external_check_exe:
    cmpw $0x5845, requested_name+8
    jne execute_external_unsupported
    cmpb $'E', requested_name+10
    jne execute_external_unsupported
    jmp execute_external_find_exe
execute_external_find_com:
    call find_program_file
    jnc execute_external_com_found
    cmpb $0, program_extension_explicit
    jne execute_external_missing
    movw $0x5845, requested_name+8
    movb $'E', requested_name+10
    call find_program_file
    jc execute_external_try_batch
    jmp execute_external_exe
execute_external_find_exe:
    call find_program_file
    jc execute_external_check_batch_fallback
    jmp execute_external_exe
execute_external_check_batch_fallback:
    cmpb $0, program_extension_explicit
    jne execute_external_missing
execute_external_find_batch:
    call find_program_file
    jc execute_external_missing
    movw program_search_directory, %ax
    movw %ax, current_directory_cluster
    call load_current_directory
    jc execute_external_missing
    movw $batch_name_buffer, %dx
    movw $0x3D00, %ax
    int $0x21
    jc execute_external_batch_open_failed
    movw %ax, batch_new_handle
    movw program_caller_directory, %dx
    movw %dx, current_directory_cluster
    call load_current_directory
    jc execute_external_batch_restore_failed
    cmpb $0, batch_active
    je execute_external_start_batch
    cmpb $4, batch_depth
    jae execute_external_batch_depth_error
    xorw %bx, %bx
    movb batch_depth, %bl
    decw %bx
    shlw $1, %bx
    movw batch_handle, %ax
    movw %ax, batch_stack(%bx)
    incb batch_depth
    jmp execute_external_activate_batch
execute_external_start_batch:
    movb $1, batch_active
    movb $1, batch_depth
execute_external_activate_batch:
    call batch_capture_arguments
    movw batch_new_handle, %ax
    movw %ax, batch_handle
    jmp batch_read_next
execute_external_batch_depth_error:
    movw batch_new_handle, %bx
    movb $0x3E, %ah
    int $0x21
    movw $batch_depth_error_message, %dx
    call print_dos_string
    clc
    ret
execute_external_batch_open_failed:
    movw program_caller_directory, %ax
    movw %ax, current_directory_cluster
    call load_current_directory
    jmp execute_external_missing
execute_external_batch_restore_failed:
    movw batch_new_handle, %bx
    movb $0x3E, %ah
    int $0x21
    jmp execute_external_disk_error
execute_external_try_batch:
    movw $0x4142, requested_name+8
    movb $'T', requested_name+10
    movw $batch_name_buffer, %di
execute_external_append_batch_extension:
    cmpb $0, (%di)
    je execute_external_append_batch_suffix
    incw %di
    jmp execute_external_append_batch_extension
execute_external_append_batch_suffix:
    movb $'.', (%di)
    incw %di
    movb $'B', (%di)
    incw %di
    movb $'A', (%di)
    incw %di
    movb $'T', (%di)
    incw %di
    movb $0, (%di)
    jmp execute_external_find_batch
execute_external_com_found:
    cmpw $0, 30(%si)
    jne execute_external_too_large
    movw 28(%si), %ax
    cmpw $0, %ax
    je execute_external_too_large
    cmpw $0xFE00, %ax
    ja execute_external_too_large
    movw 26(%si), %ax
    movw %ax, file_cluster
    movw 28(%si), %ax
    movw %ax, file_bytes_left
    call load_fat
    jc execute_external_disk_error
    movw $0x0100, com_load_offset
    movw $2847, file_cluster_limit
    movw $0x1000, %ax
    movw %ax, %es
execute_external_load_cluster:
    cmpw $0, file_bytes_left
    je execute_external_prepare_psp
    cmpw $2, file_cluster
    jb execute_external_bad_chain
    cmpw $2849, file_cluster
    jae execute_external_bad_chain
    cmpw $0, file_cluster_limit
    je execute_external_bad_chain
    decw file_cluster_limit
    movw file_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc execute_external_disk_error
    movw file_bytes_left, %cx
    cmpw $512, %cx
    jbe execute_external_chunk_ready
    movw $512, %cx
execute_external_chunk_ready:
    subw %cx, file_bytes_left
    movw %cx, com_chunk_size
    movw $SECTOR_BUFFER, %si
    movw com_load_offset, %di
    cld
    rep movsb
    movw com_chunk_size, %ax
    addw %ax, com_load_offset
    cmpw $0, file_bytes_left
    je execute_external_prepare_psp
    movw file_cluster, %ax
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jae execute_external_bad_chain
    cmpw $2, %ax
    jb execute_external_bad_chain
    movw %ax, file_cluster
    jmp execute_external_load_cluster
execute_external_prepare_psp:
    xorw %di, %di
    xorw %ax, %ax
    movw $128, %cx
    cld
    rep stosw
    movb $0xCD, %es:0
    movb $0x20, %es:1
    movw $0x2000, %es:2
    movb %cs:com_tail_length, %al
    movb %al, %es:0x80
    movw %cs:com_tail_offset, %si
    movb %cs:com_tail_length, %cl
    xorb %ch, %ch
    movw $0x81, %di
    rep movsb
    movb $0x0D, %es:(%di)
    movw $0, %es:0xFFFE
    cli
    movw $0x1000, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0xFFFE, %sp
    sti
    ljmp $0x1000, $0x0100
execute_external_unrecognized:
    stc
    ret
execute_external_unsupported:
    movw $com_unsupported_message, %dx
    call print_dos_string
    clc
    ret
execute_external_missing:
    movw $file_not_found_message, %dx
    call print_dos_string
    clc
    ret
execute_external_too_large:
    movw $com_too_large_message, %dx
    call print_dos_string
    clc
    ret
execute_external_bad_chain:
    xorw %ax, %ax
    movw %ax, %es
    movw $bad_chain_message, %dx
    call print_dos_string
    clc
    ret
execute_external_disk_error:
    xorw %ax, %ax
    movw %ax, %es
    movw $disk_error_message, %dx
    call print_dos_string
    clc
    ret

execute_external_exe:
    cmpw $0, 30(%si)
    jne execute_external_exe_invalid
    movw 28(%si), %ax
    testw %ax, %ax
    jz execute_external_exe_invalid
    cmpw $0xFF00, %ax
    ja execute_external_exe_invalid
    movw %ax, exe_file_size
    movw %ax, file_bytes_left
    movw 26(%si), %ax
    movw %ax, file_cluster
    call load_fat
    jc execute_external_disk_error
    movw $2847, file_cluster_limit
    movw $0x6000, %ax
    movw %ax, %es
    xorw %di, %di
execute_external_exe_read_cluster:
    cmpw $0, file_bytes_left
    je execute_external_exe_parse
    cmpw $2, file_cluster
    jb execute_external_exe_bad_chain
    cmpw $2849, file_cluster
    jae execute_external_exe_bad_chain
    cmpw $0, file_cluster_limit
    je execute_external_exe_bad_chain
    decw file_cluster_limit
    movw file_cluster, %ax
    addw $(DATA_FIRST_SECTOR - 2), %ax
    call disk_read_sector
    jc execute_external_disk_error
    movw file_bytes_left, %cx
    cmpw $512, %cx
    jbe execute_external_exe_chunk_ready
    movw $512, %cx
execute_external_exe_chunk_ready:
    subw %cx, file_bytes_left
    movw %cx, com_chunk_size
    movw $SECTOR_BUFFER, %si
    cld
    rep movsb
    cmpw $0, file_bytes_left
    je execute_external_exe_parse
    movw file_cluster, %ax
    call fat_next_cluster
    cmpw $0x0FF8, %ax
    jae execute_external_exe_bad_chain
    cmpw $2, %ax
    jb execute_external_exe_bad_chain
    movw %ax, file_cluster
    jmp execute_external_exe_read_cluster

execute_external_exe_parse:
    cmpw $0x5A4D, %es:0
    jne execute_external_exe_invalid
    movw %es:4, %ax
    testw %ax, %ax
    jz execute_external_exe_invalid
    cmpw $127, %ax
    ja execute_external_exe_invalid
    movw %ax, exe_page_count
    movw %es:2, %ax
    cmpw $511, %ax
    ja execute_external_exe_invalid
    movw %ax, exe_last_page_bytes
    movw exe_page_count, %ax
    cmpw $0, exe_last_page_bytes
    jne execute_external_exe_partial_page
    jmp execute_external_exe_calculate_size
execute_external_exe_partial_page:
    decw %ax
execute_external_exe_calculate_size:
    movw $512, %bx
    mulw %bx
    testw %dx, %dx
    jnz execute_external_exe_invalid
    addw exe_last_page_bytes, %ax
    jc execute_external_exe_invalid
    movw %ax, exe_declared_size
    cmpw exe_file_size, %ax
    ja execute_external_exe_invalid
    movw %es:8, %ax
    cmpw $2, %ax
    jb execute_external_exe_invalid
    cmpw $0x0FFF, %ax
    ja execute_external_exe_invalid
    shlw $4, %ax
    movw %ax, exe_header_size
    cmpw exe_declared_size, %ax
    jae execute_external_exe_invalid
    movw exe_declared_size, %ax
    subw exe_header_size, %ax
    testw %ax, %ax
    jz execute_external_exe_invalid
    cmpw $0xE000, %ax
    ja execute_external_exe_invalid
    movw %ax, exe_module_size
    movw %es:6, %ax
    movw %ax, exe_relocation_count
    movw %es:24, %ax
    movw %ax, exe_relocation_offset
    cmpw exe_header_size, %ax
    ja execute_external_exe_invalid
    movw exe_relocation_count, %cx
    cmpw $0x3FFF, %cx
    ja execute_external_exe_invalid
    shlw $2, %cx
    jc execute_external_exe_invalid
    addw %ax, %cx
    jc execute_external_exe_invalid
    cmpw exe_header_size, %cx
    ja execute_external_exe_invalid
    movw %es:10, %ax
    movw %ax, exe_minimum_allocation
    movw exe_module_size, %ax
    addw $15, %ax
    shrw $4, %ax
    movw $0x3FF0, %bx
    subw %ax, %bx
    cmpw %bx, exe_minimum_allocation
    ja execute_external_exe_invalid
    movw %es:22, %ax
    movw %ax, exe_relative_cs
    movw %es:20, %ax
    movw %ax, exe_entry_ip
    movw exe_relative_cs, %ax
    movw %ax, %dx
    shrw $12, %dx
    shlw $4, %ax
    addw exe_entry_ip, %ax
    adcw $0, %dx
    testw %dx, %dx
    jnz execute_external_exe_invalid
    cmpw exe_module_size, %ax
    jae execute_external_exe_invalid
    movw %es:14, %ax
    movw %ax, exe_relative_ss
    movw %es:16, %ax
    movw %ax, exe_initial_sp
    movw exe_relative_ss, %ax
    addw $0x10, %ax
    jc execute_external_exe_invalid
    movw %ax, %dx
    shrw $12, %dx
    shlw $4, %ax
    addw exe_initial_sp, %ax
    adcw $0, %dx
    cmpw $4, %dx
    jae execute_external_exe_invalid
    movw exe_relative_ss, %ax
    addw $0x1010, %ax
    jc execute_external_exe_invalid
    movw %ax, exe_initial_ss
    movw exe_relative_cs, %ax
    addw $0x1010, %ax
    jc execute_external_exe_invalid
    movw %ax, exe_entry_cs

    movw exe_header_size, %si
    movw exe_module_size, %cx
    movw $0x6000, %ax
    movw %ax, %ds
    movw $0x1010, %ax
    movw %ax, %es
    xorw %di, %di
    cld
    rep movsb
    xorw %ax, %ax
    movw %ax, %ds
    movw $0x6000, %ax
    movw %ax, %es

    movw exe_relocation_count, %ax
    movw %ax, exe_relocations_left
execute_external_exe_relocate:
    cmpw $0, exe_relocations_left
    je execute_external_exe_prepare_psp
    movw exe_relocation_offset, %di
    movw %es:(%di), %ax
    movw %ax, exe_relocation_target_offset
    addw $2, %di
    movw %es:(%di), %ax
    movw %ax, exe_relocation_target_segment
    addw $2, %di
    movw %di, exe_relocation_offset
    movw exe_relocation_target_segment, %ax
    movw %ax, %dx
    shrw $12, %dx
    shlw $4, %ax
    addw exe_relocation_target_offset, %ax
    adcw $0, %dx
    testw %dx, %dx
    jnz execute_external_exe_invalid
    cmpw exe_module_size, %ax
    jae execute_external_exe_invalid
    incw %ax
    cmpw exe_module_size, %ax
    jae execute_external_exe_invalid
    movw exe_relocation_target_segment, %ax
    addw $0x1010, %ax
    jc execute_external_exe_invalid
    movw %ax, %es
    movw exe_relocation_target_offset, %di
    movw %es:(%di), %ax
    addw $0x1010, %ax
    movw %ax, %es:(%di)
    movw $0x6000, %ax
    movw %ax, %es
    decw exe_relocations_left
    jmp execute_external_exe_relocate

execute_external_exe_prepare_psp:
    movw exe_module_size, %ax
    movw %ax, %dx
    andw $0x000F, %dx
    shrw $4, %ax
    addw $0x1010, %ax
    movw %ax, %es
    testw %dx, %dx
    jz execute_external_exe_zero_minimum
    movw %dx, %di
    movw $16, %cx
    subw %dx, %cx
    xorw %ax, %ax
    cld
    rep stosb
    movw %es, %ax
    incw %ax
    movw %ax, %es
execute_external_exe_zero_minimum:
    xorw %di, %di
    movw exe_minimum_allocation, %bp
execute_external_exe_zero_minimum_next:
    cmpw $0, %bp
    je execute_external_exe_create_psp
    movw $8, %cx
    xorw %ax, %ax
    rep stosw
    movw %es, %ax
    incw %ax
    movw %ax, %es
    xorw %di, %di
    decw %bp
    jmp execute_external_exe_zero_minimum_next

execute_external_exe_create_psp:
    movw $0x1000, %ax
    movw %ax, %es
    xorw %di, %di
    xorw %ax, %ax
    movw $128, %cx
    cld
    rep stosw
    movb $0xCD, %es:0
    movb $0x20, %es:1
    movw $0x5000, %es:2
    movb %cs:com_tail_length, %al
    movb %al, %es:0x80
    movw %cs:com_tail_offset, %si
    movb %cs:com_tail_length, %cl
    xorb %ch, %ch
    movw $0x81, %di
    rep movsb
    movb $0x0D, %es:(%di)
    movw exe_initial_ss, %ax
    movw exe_entry_cs, %bx
    movw exe_entry_ip, %dx
    movw exe_initial_sp, %bp
    movw exe_initial_ss, %ax
    cli
    movw %ax, %ss
    movw %bp, %sp
    movw $0x1000, %ax
    movw %ax, %ds
    movw %ax, %es
    sti
    pushw %bx
    pushw %dx
    lret
execute_external_exe_invalid:
    xorw %ax, %ax
    movw %ax, %es
    movw $exe_invalid_message, %dx
    call print_dos_string
    clc
    ret
execute_external_exe_bad_chain:
    xorw %ax, %ax
    movw %ax, %es
    movw $bad_chain_message, %dx
    call print_dos_string
    clc
    ret

parse_program_command:
    pushw %ax
    pushw %bx
    pushw %cx
    pushw %dx
    pushw %si
    pushw %di
    movw $requested_name, %di
    movw $11, %cx
    movb $' ', %al
    cld
    rep stosb
    movw $input_buffer+2, %si
    movw $batch_name_buffer, %di
    movb input_buffer+1, %cl
    xorb %ch, %ch
parse_program_capture_name:
    jcxz parse_program_capture_done
    lodsb
    cmpb $' ', %al
    je parse_program_capture_done
    cmpb $0x0D, %al
    je parse_program_capture_done
    cmpw $(batch_name_buffer+12), %di
    jae parse_program_capture_done
    stosb
    loop parse_program_capture_name
parse_program_capture_done:
    movb $0, (%di)
    movb $0, filename_base_count
    movb $0, filename_extension_count
    movb $0, filename_extension_mode
    movb $0, program_extension_explicit
    movb $0, com_tail_length
    movw $input_buffer+2, %si
    movb input_buffer+1, %cl
    xorb %ch, %ch
parse_program_name_next:
    jcxz parse_program_name_done
    lodsb
    decw %cx
    cmpb $' ', %al
    je parse_program_name_tail
    cmpb $'.', %al
    je parse_program_name_dot
    cmpb $0, filename_extension_mode
    jne parse_program_name_extension
    cmpb $8, filename_base_count
    jae parse_program_name_invalid
    xorw %bx, %bx
    movb filename_base_count, %bl
    movb %al, requested_name(%bx)
    incb filename_base_count
    jmp parse_program_name_next
parse_program_name_extension:
    cmpb $3, filename_extension_count
    jae parse_program_name_invalid
    xorw %bx, %bx
    movb filename_extension_count, %bl
    addw $8, %bx
    movb %al, requested_name(%bx)
    incb filename_extension_count
    jmp parse_program_name_next
parse_program_name_dot:
    cmpb $0, filename_extension_mode
    jne parse_program_name_invalid
    cmpb $0, filename_base_count
    je parse_program_name_invalid
    movb $1, filename_extension_mode
    movb $1, program_extension_explicit
    jmp parse_program_name_next
parse_program_name_tail:
    movw %si, com_tail_offset
    decw com_tail_offset
    movb %cl, com_tail_length
    incb com_tail_length
    jmp parse_program_name_validate
parse_program_name_done:
    movb $0, com_tail_length
parse_program_name_validate:
    cmpb $0, filename_base_count
    je parse_program_name_invalid
    cmpb $1, filename_extension_mode
    jne parse_program_name_add_com
    cmpb $0, filename_extension_count
    je parse_program_name_invalid
    clc
    jmp parse_program_name_return
parse_program_name_add_com:
    movw $0x4F43, requested_name+8
    movb $'M', requested_name+10
    clc
    jmp parse_program_name_return
parse_program_name_invalid:
    stc
parse_program_name_return:
    popw %di
    popw %si
    popw %dx
    popw %cx
    popw %bx
    popw %ax
    ret

int20_handler:
    pushw %bp
    movw %sp, %bp
    movw $com_return, 2(%bp)
    movw $0, 4(%bp)
    popw %bp
    iret

com_return:
    cli
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0xC000, %sp
    sti
    call initialize_mcb
    call shell_finish_redirection
    cmpb $0, batch_active
    jne batch_read_next
    jmp shell_loop

.section .rodata
banner:
    .asciz "MiniSO-DOS 0.823 - kernel educacional 16-bit$"
introduction:
    .asciz "\r\nAPI de servicos INT 21h; entrada/saida via BIOS.\r\nDigite HELP.\r\n$"
prompt:
    .asciz "A:\\> $"
help_message:
    .asciz "\r\nComandos: HELP VER MEM CLS ECHO DIR TYPE CD MD RD DEL REN COPY PATH CALL SHIFT, programas .COM/.EXE e scripts .BAT\r\n$"
version_message:
    .asciz "\r\nMiniSO-DOS 0.823, ambiente real-mode independente.\r\n$"
memory_message:
    .asciz "\r\nMemoria convencional reportada pela BIOS: $"
memory_suffix:
    .asciz " KiB\r\n$"
unknown_message:
    .asciz "\r\nComando desconhecido. Digite HELP.\r\n$"
newline:
    .asciz "\r\n$"
command_help:
    .asciz "HELP"
command_ver:
    .asciz "VER"
command_mem:
    .asciz "MEM"
command_cls:
    .asciz "CLS"
command_echo:
    .asciz "ECHO"
command_dir:
    .asciz "DIR"
command_type:
    .asciz "TYPE"
command_shift:
    .asciz "SHIFT"
directory_header:
    .asciz "\r\n Directory of A:\\\r\n\r\n$"
two_spaces:
    .asciz "  $"
bytes_suffix:
    .asciz " bytes\r\n$"
directory_suffix:
    .asciz "<DIR>\r\n$"
file_not_found_message:
    .asciz "\r\nFile not found.\r\n$"
bad_filename_message:
    .asciz "\r\nInvalid 8.3 filename.\r\n$"
rename_usage_message:
    .asciz "\r\nUso: REN <nome-antigo> <nome-novo>\r\n$"
rename_missing_message:
    .asciz "\r\nArquivo de origem nao encontrado.\r\n$"
rename_exists_message:
    .asciz "\r\nDestino ja existe ou origem protegida.\r\n$"
rename_disk_error_message:
    .asciz "\r\nErro ao renomear arquivo no disco.\r\n$"
rename_success_message:
    .asciz "\r\nArquivo renomeado.\r\n$"
path_usage_message:
    .asciz "\r\nInforme um unico caminho/nome 8.3.\r\n$"
path_operation_error_message:
    .asciz "\r\nOperacao de caminho/arquivo falhou.\r\n$"
path_header_message:
    .asciz "PATH=$"
path_command_usage_message:
    .asciz "\r\nUso: PATH [diretorio1;diretorio2] (ate 63 caracteres).\r\n$"
wildcard_usage_message:
    .asciz "\r\nUso: DIR [padrao 8.3 com * e ?].\r\n$"
copy_usage_message:
    .asciz "\r\nUso: COPY <origem> <destino> (nomes 8.3)\r\n$"
copy_source_error_message:
    .asciz "\r\nArquivo de origem nao encontrado.\r\n$"
copy_exists_message:
    .asciz "\r\nDestino ja existe; arquivo nao foi sobrescrito.\r\n$"
copy_success_message:
    .asciz "\r\n1 arquivo copiado.\r\n$"
copy_error_message:
    .asciz "\r\nCOPY falhou; o destino pode conter dados parciais.\r\n$"
file_too_large_message:
    .asciz "\r\nFile exceeds this TYPE implementation limit.\r\n$"
bad_chain_message:
    .asciz "\r\nInvalid or truncated FAT chain.\r\n$"
disk_error_message:
    .asciz "\r\nDisk read error.\r\n$"
com_unsupported_message:
    .asciz "\r\nOnly 8.3 .COM and MZ .EXE programs are supported.\r\n$"
com_too_large_message:
    .asciz "\r\nCOM file is empty, too large, or invalid.\r\n$"
exe_invalid_message:
    .asciz "\r\nInvalid or unsupported MZ .EXE file.\r\n$"
autoexec_filename:
    .asciz "AUTOEXEC.BAT"
batch_line_too_long_message:
    .asciz "\r\nLinha de batch excede 79 caracteres.\r\n$"
batch_read_error_message:
    .asciz "\r\nErro ao ler arquivo de batch.\r\n$"
batch_open_error_message:
    .asciz "\r\nErro ao abrir AUTOEXEC.BAT.\r\n$"
batch_close_error_message:
    .asciz "\r\nErro ao fechar arquivo de batch.\r\n$"
batch_depth_error_message:
    .asciz "\r\nLimite de quatro arquivos de batch aninhados atingido.\r\n$"
call_usage_message:
    .asciz "\r\nUso: CALL <comando ou arquivo>\r\n$"
shift_error_message:
    .asciz "\r\nSHIFT so pode ser usado em um arquivo .BAT.\r\n$"
redirect_error_message:
    .asciz "\r\nRedirecionamento invalido ou nao foi possivel criar o arquivo.\r\n$"
redirect_close_error_message:
    .asciz "\r\nErro ao fechar arquivo redirecionado.\r\n$"
redirect_write_error_message:
    .asciz "\r\nErro ao gravar arquivo redirecionado.\r\n$"

.section .data
input_buffer:
    .byte 80
    .byte 0
    .space 81
serial_character:
    .byte 0
input_limit:
    .byte 0
data_drive:
    .byte 0
api_user_segment:
    .word 0
api_path_offset:
    .word 0
api_user_offset:
    .word 0
api_user_handle:
    .word 0
api_handle_pointer:
    .word 0
api_directory_cluster:
    .word 0
api_directory_entry_count:
    .word 0
api_directory_scan_cluster:
    .word 0
api_directory_buffer_offset:
    .word 0
api_directory_cluster_count:
    .word 0
api_directory_save_index:
    .word 0
api_directory_old_entry_count:
    .word 0
api_directory_previous_cluster:
    .word 0
api_directory_new_cluster:
    .word 0
api_directory_new_buffer_offset:
    .word 0
api_directory_clusters:
    .space 28
fat_loaded:
    .byte 0
api_parent_directory:
    .word 0
api_new_directory_cluster:
    .word 0
api_new_path_segment:
    .word 0
api_new_path_offset:
    .word 0
current_directory_cluster:
    .word 0
path_value:
    .space 64
path_component:
    .space 13
path_component_length:
    .byte 0
path_component_invalid:
    .byte 0
path_search_offset:
    .word 0
path_search_final:
    .byte 0
path_saved_directory:
    .word 0
path_requested_name:
    .space 11
program_caller_directory:
    .word 0
program_search_directory:
    .word 0
program_entry:
    .space 32
wildcard_pattern:
    .space 11
wildcard_extension_mode:
    .byte 0
wildcard_base_count:
    .byte 0
wildcard_extension_count:
    .byte 0
shell_copy_source_offset:
    .word 0
shell_copy_destination_offset:
    .word 0
shell_copy_source_handle:
    .word 0
shell_copy_destination_handle:
    .word 0
shell_copy_count:
    .word 0
shell_copy_buffer:
    .space 512
api_mcb_request:
    .word 0
api_mcb_target:
    .word 0
api_mcb_scan:
    .word 0
api_mcb_next:
    .word 0
api_mcb_new_segment:
    .word 0
api_mcb_maximum:
    .word 0
api_mcb_old_size:
    .word 0
api_mcb_combined_size:
    .word 0
api_mcb_saved_type:
    .byte 0
api_request_left:
    .word 0
api_read_count:
    .word 0
api_chunk_size:
    .word 0
api_sector_offset:
    .word 0
api_file_left_low:
    .word 0
api_file_left_high:
    .word 0
api_open_mode:
    .byte 0
api_create_attributes:
    .word 0
api_entry_index:
    .word 0
api_new_handle:
    .word 0
api_handles:
    .space 128
fs_scan_cluster:
    .word 0
fs_allocated_cluster:
    .word 0
fs_free_cluster:
    .word 0
fs_next_cluster:
    .word 0
fs_cluster_limit:
    .word 0
disk_sector:
    .byte 0
disk_flags:
    .word 0
filename_base_count:
    .byte 0
filename_extension_count:
    .byte 0
filename_extension_mode:
    .byte 0
requested_name:
    .space 11
file_cluster:
    .word 0
file_bytes_left:
    .word 0
file_cluster_limit:
    .word 0
number_low:
    .word 0
number_high:
    .word 0
com_load_offset:
    .word 0
com_chunk_size:
    .word 0
com_tail_offset:
    .word 0
com_tail_length:
    .byte 0
batch_name_buffer:
    .space 13
batch_handle:
    .word 0
batch_new_handle:
    .word 0
batch_active:
    .byte 0
batch_depth:
    .byte 0
batch_overflow:
    .byte 0
batch_character:
    .byte 0
batch_stack:
    .space 8
batch_arguments:
    .space 320
batch_argument_frame:
    .word 0
batch_expand_remaining:
    .word 0
batch_expand_buffer:
    .space 80
call_line_length:
    .byte 0
redirect_filename:
    .space 13
redirect_handle:
    .word 0
redirect_active:
    .byte 0
redirect_error:
    .byte 0
redirect_character:
    .byte 0
program_extension_explicit:
    .byte 0
exe_file_size:
    .word 0
exe_page_count:
    .word 0
exe_last_page_bytes:
    .word 0
exe_declared_size:
    .word 0
exe_header_size:
    .word 0
exe_module_size:
    .word 0
exe_relocation_count:
    .word 0
exe_relocation_offset:
    .word 0
exe_minimum_allocation:
    .word 0
exe_relative_cs:
    .word 0
exe_entry_ip:
    .word 0
exe_relative_ss:
    .word 0
exe_initial_sp:
    .word 0
exe_initial_ss:
    .word 0
exe_entry_cs:
    .word 0
exe_relocations_left:
    .word 0
exe_relocation_target_offset:
    .word 0
exe_relocation_target_segment:
    .word 0
