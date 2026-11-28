OUTPUT_FORMAT("binary")
ENTRY(_start)

SECTIONS {
    . = 0x0100;

    .text : {
        *(.text.startup)
        *(.text*)
    }

    .rodata : {
        *(.rodata*)
    }

    .data : {
        *(.data*)
    }

    .bss (NOLOAD) : {
        __bss_start = .;
        *(.bss*)
        *(COMMON)
        __bss_end = .;
    }

    __bss_size = __bss_end - __bss_start;

    /DISCARD/ : {
        *(.comment)
        *(.note*)
        *(.eh_frame*)
    }

    ASSERT(__bss_end <= 0xFE00, "COM image and BSS exceed one segment")
}