#!/usr/bin/env python3
import argparse
import struct
from pathlib import Path


SECTOR_SIZE = 512
TOTAL_SECTORS = 2880
RESERVED_SECTORS = 8
LOADER_SECTORS = RESERVED_SECTORS - 1
FAT_SECTORS = 9
ROOT_ENTRIES = 224
ROOT_SECTORS = 14
ROOT_START = RESERVED_SECTORS + 2 * FAT_SECTORS
DATA_START = ROOT_START + ROOT_SECTORS
KERNEL_SECTORS = 32
KERNEL_FIRST_CLUSTER = 2
KERNEL_NAME = b"KERNEL  SYS"
SAMPLE_NAME = b"README  TXT"
HELLO_NAME = b"HELLO   COM"
RETURN_NAME = b"RETURN  COM"
ARGS_NAME = b"ARGS    COM"
BIG_NAME = b"BIG     BIN"
MZ_NAME = b"MZHELLO EXE"


def set_fat12_entry(fat, cluster, value):
    offset = cluster + cluster // 2
    if cluster & 1:
        fat[offset] = (fat[offset] & 0x0F) | ((value << 4) & 0xF0)
        fat[offset + 1] = (value >> 4) & 0xFF
    else:
        fat[offset] = value & 0xFF
        fat[offset + 1] = (fat[offset + 1] & 0xF0) | ((value >> 8) & 0x0F)


def set_fat12_chain(fat, first_cluster, cluster_count):
    for index in range(cluster_count):
        cluster = first_cluster + index
        value = cluster + 1 if index + 1 < cluster_count else 0xFFF
        set_fat12_entry(fat, cluster, value)


def make_directory_entry(name, attributes, first_cluster, size):
    entry = bytearray(32)
    entry[:11] = name
    entry[11] = attributes
    struct.pack_into("<H", entry, 26, first_cluster)
    struct.pack_into("<I", entry, 28, size)
    return entry


def main():
    parser = argparse.ArgumentParser(
        description="Build a bootable MiniSO-DOS FAT12 floppy image."
    )
    parser.add_argument("--boot", required=True, type=Path)
    parser.add_argument("--loader", required=True, type=Path)
    parser.add_argument("--kernel", required=True, type=Path)
    parser.add_argument("--fileapi", required=True, type=Path)
    parser.add_argument("--memdemo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    boot = args.boot.read_bytes()
    loader = args.loader.read_bytes()
    kernel = args.kernel.read_bytes()
    fileapi = args.fileapi.read_bytes()
    memdemo = args.memdemo.read_bytes()
    if len(boot) != SECTOR_SIZE or boot[510:512] != b"\x55\xaa":
        parser.error("boot sector must be 512 bytes and end in 55 AA")
    if struct.unpack_from("<H", boot, 14)[0] != RESERVED_SECTORS:
        parser.error("boot sector BPB must reserve 8 sectors for the loader")
    if not loader or len(loader) > LOADER_SECTORS * SECTOR_SIZE:
        parser.error("second-stage loader must fit in reserved sectors 1 through 7")
    if not kernel or len(kernel) > KERNEL_SECTORS * SECTOR_SIZE:
        parser.error("kernel must fit within 32 sectors")
    if not fileapi or len(fileapi) > 0xFE00:
        parser.error("file API test program must fit in a COM segment")
    if not memdemo or len(memdemo) > 0xFE00:
        parser.error("C library demo must fit in a COM segment")

    image = bytearray(TOTAL_SECTORS * SECTOR_SIZE)
    image[:SECTOR_SIZE] = boot
    image[SECTOR_SIZE:SECTOR_SIZE + len(loader)] = loader
    kernel_offset = DATA_START * SECTOR_SIZE
    image[kernel_offset:kernel_offset + len(kernel)] = kernel
    sample = (
        b"MiniSO-DOS FAT12 volume\r\n"
        b"Read with TYPE README.TXT.\r\n"
        b"Kernel: real mode, BIOS, INT 21h.\r\n"
    ) * 8
    hello_com = (
        bytes.fromhex("ba0c01b409cd21b8004ccd21")
        + b"Hello from HELLO.COM!\r\n$"
    )
    return_com = b"\xC3"
    args_com = bytes.fromhex(
        "be81008a0e800030edb25bb402cd21e309ac88c2b402cd21e2f7"
        "b25db402cd21b8004ccd21"
    )
    autoexec_batch = b"ECHO AUTOEXEC READY\r\n"
    demo_batch = (
        b"ECHO BATCH START\r\n"
        b"ECHO BATCH ARG %1 %2\r\n"
        b"CALL CHILD NESTED\r\n"
        b"ECHO BATCH AFTER CALL %1 %2\r\n"
        b"SHIFT\r\n"
        b"ECHO BATCH SHIFT %1\r\n"
        b"HELLO\r\n"
        b"MZHELLO\r\n"
        b"ECHO BATCH END\r\n"
    )
    child_batch = b"ECHO CHILD BATCH %1\r\n"
    path_batch = b"ECHO PATH BATCH\r\n"
    pathonly_com = (
        bytes.fromhex("ba0c01b409cd21b8004ccd21")
        + b"Hello from PATHONLY.COM!\r\n$"
    )
    exe_code = (
        bytes.fromhex("b800008ed8ba1100b409cd21b8004ccd21")
        + b"Hello from MZ.EXE!\r\n$"
    )
    exe_size = 32 + len(exe_code)
    exe_header = bytearray(32)
    struct.pack_into(
        "<14H",
        exe_header,
        0,
        0x5A4D,
        exe_size % SECTOR_SIZE,
        (exe_size + SECTOR_SIZE - 1) // SECTOR_SIZE,
        1,
        2,
        0x10,
        0xFFFF,
        0,
        0xFFFE,
        0,
        0,
        0,
        28,
        0,
    )
    struct.pack_into("<HH", exe_header, 28, 1, 0)
    hello_exe = bytes(exe_header) + exe_code
    big_data = bytes(index & 0xFF for index in range(70000))

    fat = bytearray(FAT_SECTORS * SECTOR_SIZE)
    fat[:3] = b"\xF0\xFF\xFF"
    kernel_clusters = (len(kernel) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, KERNEL_FIRST_CLUSTER, kernel_clusters)
    sample_cluster = KERNEL_FIRST_CLUSTER + KERNEL_SECTORS
    sample_clusters = (len(sample) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, sample_cluster, sample_clusters)
    hello_cluster = sample_cluster + sample_clusters
    set_fat12_chain(fat, hello_cluster, 1)
    return_cluster = hello_cluster + 1
    set_fat12_chain(fat, return_cluster, 1)
    args_cluster = return_cluster + 1
    set_fat12_chain(fat, args_cluster, 1)
    big_cluster = args_cluster + 1
    big_clusters = (len(big_data) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, big_cluster, big_clusters)
    exe_cluster = big_cluster + big_clusters
    set_fat12_chain(fat, exe_cluster, 1)
    fileapi_cluster = exe_cluster + 1
    fileapi_clusters = (len(fileapi) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, fileapi_cluster, fileapi_clusters)
    autoexec_cluster = fileapi_cluster + fileapi_clusters
    autoexec_clusters = (len(autoexec_batch) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, autoexec_cluster, autoexec_clusters)
    batch_cluster = autoexec_cluster + autoexec_clusters
    batch_clusters = (len(demo_batch) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, batch_cluster, batch_clusters)
    bin_cluster = batch_cluster + batch_clusters
    set_fat12_chain(fat, bin_cluster, 1)
    child_cluster = bin_cluster + 1
    set_fat12_chain(fat, child_cluster, 1)
    path_batch_cluster = child_cluster + 1
    set_fat12_chain(fat, path_batch_cluster, 1)
    pathonly_cluster = path_batch_cluster + 1
    set_fat12_chain(fat, pathonly_cluster, 1)
    memdemo_cluster = pathonly_cluster + 1
    memdemo_clusters = (len(memdemo) + SECTOR_SIZE - 1) // SECTOR_SIZE
    set_fat12_chain(fat, memdemo_cluster, memdemo_clusters)
    fat1_offset = RESERVED_SECTORS * SECTOR_SIZE
    fat2_offset = (RESERVED_SECTORS + FAT_SECTORS) * SECTOR_SIZE
    image[fat1_offset:fat1_offset + len(fat)] = fat
    image[fat2_offset:fat2_offset + len(fat)] = fat

    root_offset = ROOT_START * SECTOR_SIZE
    entries = [
        make_directory_entry(KERNEL_NAME, 0x07,
                             KERNEL_FIRST_CLUSTER, len(kernel)),
        make_directory_entry(SAMPLE_NAME, 0x20, sample_cluster, len(sample)),
        make_directory_entry(HELLO_NAME, 0x20, hello_cluster,
                             len(hello_com)),
        make_directory_entry(RETURN_NAME, 0x20, return_cluster,
                             len(return_com)),
        make_directory_entry(ARGS_NAME, 0x20, args_cluster, len(args_com)),
        make_directory_entry(BIG_NAME, 0x20, big_cluster, len(big_data)),
        make_directory_entry(MZ_NAME, 0x20, exe_cluster, len(hello_exe)),
        make_directory_entry(b"FILEAPI COM", 0x20, fileapi_cluster,
                             len(fileapi)),
        make_directory_entry(b"AUTOEXECBAT", 0x20, autoexec_cluster,
                             len(autoexec_batch)),
        make_directory_entry(b"BATCH   BAT", 0x20, batch_cluster,
                             len(demo_batch)),
        make_directory_entry(b"CHILD   BAT", 0x20, child_cluster,
                             len(child_batch)),
        make_directory_entry(b"BIN        ", 0x10, bin_cluster, 0),
        make_directory_entry(b"MEMDEMO COM", 0x20, memdemo_cluster,
                             len(memdemo)),
    ]
    for index, entry in enumerate(entries):
        start = root_offset + index * 32
        image[start:start + 32] = entry

    sample_offset = (DATA_START + sample_cluster - 2) * SECTOR_SIZE
    image[sample_offset:sample_offset + len(sample)] = sample
    hello_offset = (DATA_START + hello_cluster - 2) * SECTOR_SIZE
    image[hello_offset:hello_offset + len(hello_com)] = hello_com
    return_offset = (DATA_START + return_cluster - 2) * SECTOR_SIZE
    image[return_offset:return_offset + len(return_com)] = return_com
    args_offset = (DATA_START + args_cluster - 2) * SECTOR_SIZE
    image[args_offset:args_offset + len(args_com)] = args_com
    big_offset = (DATA_START + big_cluster - 2) * SECTOR_SIZE
    image[big_offset:big_offset + len(big_data)] = big_data
    exe_offset = (DATA_START + exe_cluster - 2) * SECTOR_SIZE
    image[exe_offset:exe_offset + len(hello_exe)] = hello_exe
    fileapi_offset = (DATA_START + fileapi_cluster - 2) * SECTOR_SIZE
    image[fileapi_offset:fileapi_offset + len(fileapi)] = fileapi
    autoexec_offset = (DATA_START + autoexec_cluster - 2) * SECTOR_SIZE
    image[autoexec_offset:autoexec_offset + len(autoexec_batch)] = autoexec_batch
    batch_offset = (DATA_START + batch_cluster - 2) * SECTOR_SIZE
    image[batch_offset:batch_offset + len(demo_batch)] = demo_batch
    child_offset = (DATA_START + child_cluster - 2) * SECTOR_SIZE
    image[child_offset:child_offset + len(child_batch)] = child_batch
    path_batch_offset = (DATA_START + path_batch_cluster - 2) * SECTOR_SIZE
    image[path_batch_offset:path_batch_offset + len(path_batch)] = path_batch
    pathonly_offset = (DATA_START + pathonly_cluster - 2) * SECTOR_SIZE
    image[pathonly_offset:pathonly_offset + len(pathonly_com)] = pathonly_com
    memdemo_offset = (DATA_START + memdemo_cluster - 2) * SECTOR_SIZE
    image[memdemo_offset:memdemo_offset + len(memdemo)] = memdemo
    bin_directory = bytearray(SECTOR_SIZE)
    bin_entries = [
        make_directory_entry(b".          ", 0x10, bin_cluster, 0),
        make_directory_entry(b"..         ", 0x10, 0, 0),
        make_directory_entry(HELLO_NAME, 0x20, hello_cluster, len(hello_com)),
        make_directory_entry(b"PATHBAT BAT", 0x20, path_batch_cluster,
                             len(path_batch)),
        make_directory_entry(b"PATHONLYCOM", 0x20, pathonly_cluster,
                             len(pathonly_com)),
    ]
    for index, entry in enumerate(bin_entries):
        start = index * 32
        bin_directory[start:start + 32] = entry
    bin_offset = (DATA_START + bin_cluster - 2) * SECTOR_SIZE
    image[bin_offset:bin_offset + SECTOR_SIZE] = bin_directory

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(image)
    print("Created FAT12 image {} ({} bytes)".format(args.output, len(image)))


if __name__ == "__main__":
    main()
