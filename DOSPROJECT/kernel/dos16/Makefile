AS = as
LD = ld
OBJCOPY = objcopy
CC16 ?= gcc
AR ?= ar
QEMU ?= qemu-system-i386
BUILD_DIR = build
BOOT = $(BUILD_DIR)/boot.bin
LOADER = $(BUILD_DIR)/loader.bin
KERNEL = $(BUILD_DIR)/kernel.bin
FILEAPI = $(BUILD_DIR)/fileapi.com
MEMOBJ = $(BUILD_DIR)/mem.o
LIBMINISO = $(BUILD_DIR)/libminisodos.a
MEMDEMO = $(BUILD_DIR)/memdemo.com
IMAGE = $(BUILD_DIR)/miniso-dos16.img
KERNEL_SECTORS = 32
LOADER_SECTORS = 7
CFLAGS16 = -m16 -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding \
	-fno-builtin -fno-pic -fno-pie -fno-stack-protector \
	-fno-unwind-tables -fno-asynchronous-unwind-tables -mno-sse -mno-mmx \
	-ILibsC/include

.PHONY: all image libc run test clean

all: image libc

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/boot.o: boot.S | $(BUILD_DIR)
	$(AS) --32 -o $@ $<

$(BOOT): $(BUILD_DIR)/boot.o
	$(LD) -m elf_i386 -e boot_start -Ttext 0x7C00 \
		--oformat binary -o $@ $<
	test "$$(wc -c < $@)" -eq 512

$(BUILD_DIR)/loader.o: loader.S | $(BUILD_DIR)
	$(AS) --32 -o $@ $<

$(BUILD_DIR)/loader.elf: $(BUILD_DIR)/loader.o
	$(LD) -m elf_i386 -e loader_entry -Ttext 0xC200 -o $@ $<

$(LOADER): $(BUILD_DIR)/loader.elf
	$(OBJCOPY) -O binary $< $@
	test "$$(wc -c < $@)" -le $$(($(LOADER_SECTORS) * 512))

$(BUILD_DIR)/kernel.o: kernel.S | $(BUILD_DIR)
	$(AS) --32 -o $@ $<

$(BUILD_DIR)/fileapi.o: tests/fileapi.S | $(BUILD_DIR)
	$(AS) --32 -o $@ $<

$(FILEAPI): $(BUILD_DIR)/fileapi.o
	$(LD) -m elf_i386 -e fileapi_start -Ttext 0x100 \
		--oformat binary -o $@ $<

$(BUILD_DIR)/crt0.o: crt0.s | $(BUILD_DIR)
	$(AS) --32 -o $@ $<

$(BUILD_DIR)/memdemo_main.o: LibsC/main.c LibsC/include/mem.h | $(BUILD_DIR)
	$(CC16) $(CFLAGS16) -c $< -o $@

$(MEMOBJ): LibsC/src/mem.c LibsC/include/mem.h | $(BUILD_DIR)
	$(CC16) $(CFLAGS16) -c $< -o $@

$(LIBMINISO): $(MEMOBJ)
	$(AR) rcs $@ $^

libc: $(LIBMINISO) $(BUILD_DIR)/crt0.o

$(MEMDEMO): $(BUILD_DIR)/crt0.o $(BUILD_DIR)/memdemo_main.o \
		$(LIBMINISO) linker_com.ld
	$(LD) -m elf_i386 -T linker_com.ld -o $@ \
		$(BUILD_DIR)/crt0.o $(BUILD_DIR)/memdemo_main.o $(LIBMINISO)

$(BUILD_DIR)/kernel.elf: $(BUILD_DIR)/kernel.o linker.ld
	$(LD) -m elf_i386 -T linker.ld -o $@ $(BUILD_DIR)/kernel.o

$(KERNEL): $(BUILD_DIR)/kernel.elf
	$(OBJCOPY) -O binary $< $@
	test "$$(wc -c < $@)" -le $$(($(KERNEL_SECTORS) * 512))

$(IMAGE): $(BOOT) $(LOADER) $(KERNEL) $(FILEAPI) $(MEMDEMO) tools/mkfat12.py
	python3 tools/mkfat12.py --boot $(BOOT) --loader $(LOADER) \
		--kernel $(KERNEL) --fileapi $(FILEAPI) \
		--memdemo $(MEMDEMO) --output $@

image: $(IMAGE)

run: $(IMAGE)
	$(QEMU) -machine pc -m 16M -boot a \
		-drive file=$(IMAGE),format=raw,if=floppy \
		-serial stdio -monitor none

test: $(IMAGE)
	python3 tests/integration.py $(IMAGE) $(QEMU)

clean:
	rm -rf $(BUILD_DIR)
