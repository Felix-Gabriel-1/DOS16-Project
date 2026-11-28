OUTPUT_FORMAT(elf32-i386)
ENTRY(kernel_entry)

SECTIONS
{
    . = 0x7E00;
    .text : { *(.text) }
    .rodata : { *(.rodata) }
    .data : { *(.data) }
    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
