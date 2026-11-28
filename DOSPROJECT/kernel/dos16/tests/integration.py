#!/usr/bin/env python3
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time


SECTOR_SIZE = 512
FAT1_LBA = 8
FAT2_LBA = 17
ROOT_LBA = 26
DATA_LBA = 40


def fat12_entry(fat, cluster):
    offset = cluster + cluster // 2
    value = struct.unpack_from("<H", fat, offset)[0]
    return value >> 4 if cluster & 1 else value & 0x0FFF


def find_entry(root, name, deleted=False):
    for offset in range(0, len(root), 32):
        entry = root[offset:offset + 32]
        if entry[0] == 0xE5:
            if deleted and entry[1:11] == name[1:]:
                return entry
            continue
        if not deleted and entry[:11] == name:
            return entry
    return None


def run_qemu(image, qemu, commands):
    temporary = tempfile.TemporaryDirectory(prefix="miniso-dos16-")
    image_path = os.path.join(temporary.name, "disk.img")
    monitor_path = os.path.join(temporary.name, "monitor.sock")
    serial_path = os.path.join(temporary.name, "serial.txt")
    shutil.copyfile(image, image_path)
    process = subprocess.Popen(
        [
            qemu, "-machine", "pc", "-m", "16M", "-boot", "a",
            "-drive", "file={},format=raw,if=floppy".format(image_path),
            "-display", "none", "-serial", "file:{}".format(serial_path),
            "-monitor", "unix:{},server,nowait".format(monitor_path),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    monitor = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        deadline = time.time() + 10
        while True:
            if process.poll() is not None:
                raise RuntimeError(process.stderr.read().decode(errors="replace"))
            try:
                monitor.connect(monitor_path)
                break
            except OSError:
                if time.time() >= deadline:
                    raise RuntimeError("QEMU monitor did not become available")
                time.sleep(0.05)

        monitor.settimeout(0.1)
        time.sleep(2)
        drain_monitor(monitor)
        for command in commands:
            prompt_count = read_serial(serial_path).count("A:\\> ")
            for character in command.lower():
                key = (
                    "spc" if character == " "
                    else "shift-dot" if character == ">"
                    else "shift-8" if character == "*"
                    else "shift-slash" if character == "?"
                    else "dot" if character == "."
                    else character
                )
                monitor.sendall(("sendkey {}\n".format(key)).encode("ascii"))
                time.sleep(0.06)
                drain_monitor(monitor)
            monitor.sendall(b"sendkey ret\n")
            wait_for_prompt(serial_path, prompt_count)
            drain_monitor(monitor)

        monitor.sendall(b"quit\n")
        process.wait(timeout=5)
        with open(serial_path, "r", encoding="ascii", errors="replace") as serial:
            output = serial.read()
        with open(image_path, "rb") as disk:
            disk_image = disk.read()
        return output, disk_image
    finally:
        monitor.close()
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=5)
        temporary.cleanup()


def drain_monitor(monitor):
    while True:
        try:
            if not monitor.recv(4096):
                return
        except socket.timeout:
            return


def read_serial(serial_path):
    if not os.path.exists(serial_path):
        return ""
    with open(serial_path, "r", encoding="ascii", errors="replace") as serial:
        return serial.read()


def wait_for_prompt(serial_path, previous_count):
    deadline = time.time() + 10
    while time.time() < deadline:
        time.sleep(0.05)
        if read_serial(serial_path).count("A:\\> ") > previous_count:
            return
    raise RuntimeError("DOS prompt did not return after command")


def check_fat_mirrors(image):
    fat1 = image[FAT1_LBA * SECTOR_SIZE:FAT2_LBA * SECTOR_SIZE]
    fat2 = image[FAT2_LBA * SECTOR_SIZE:26 * SECTOR_SIZE]
    assert fat1 == fat2, "FAT copies differ"
    return fat1


def check_file_api(image, qemu):
    output, disk = run_qemu(image, qemu, ["FILEAPI", "FILEAPI"])
    assert output.count("[API OK]") == 2, output
    fat = check_fat_mirrors(disk)
    root = disk[ROOT_LBA * SECTOR_SIZE:40 * SECTOR_SIZE]
    directory = find_entry(root, b"\xE5ESTDIR    ", deleted=True)
    assert directory is not None, "removed directory entry missing"
    directory_cluster = struct.unpack_from("<H", directory, 26)[0]
    assert fat12_entry(fat, directory_cluster) == 0, "directory cluster not freed"

    start = (DATA_LBA + directory_cluster - 2) * SECTOR_SIZE
    subdirectory = disk[start:start + SECTOR_SIZE]
    file_entry = subdirectory[64:96]
    assert file_entry[0] == 0xE5 and file_entry[1:11] == b"ENAMED TXT"
    file_cluster = struct.unpack_from("<H", file_entry, 26)[0]
    assert fat12_entry(fat, file_cluster) == 0, "file cluster not freed"


def read_fat_file(image, fat, root, name):
    entry = find_entry(root, name)
    assert entry is not None, "missing file {}".format(name)
    size = struct.unpack_from("<I", entry, 28)[0]
    cluster = struct.unpack_from("<H", entry, 26)[0]
    contents = bytearray()
    visited = set()
    while cluster < 0x0FF8:
        assert cluster >= 2 and cluster not in visited, "invalid FAT chain"
        visited.add(cluster)
        offset = (DATA_LBA + cluster - 2) * SECTOR_SIZE
        contents.extend(image[offset:offset + SECTOR_SIZE])
        cluster = fat12_entry(fat, cluster)
    return bytes(contents[:size])


def check_copy_command(image, qemu):
    output, disk = run_qemu(
        image, qemu, ["COPY README.TXT COPY.TXT", "COPY README.TXT COPY.TXT", "DIR"]
    )
    assert "1 arquivo copiado." in output, output
    assert "Destino ja existe" in output, output
    assert "COPY.TXT" in output, output
    fat = check_fat_mirrors(disk)
    root = disk[ROOT_LBA * SECTOR_SIZE:40 * SECTOR_SIZE]
    assert read_fat_file(disk, fat, root, b"COPY    TXT") == read_fat_file(
        disk, fat, root, b"README  TXT"
    )


def check_shell_file_commands(image, qemu):
    commands = [
        "MD TEMP",
        "CD TEMP",
        "CD ..",
        "RD TEMP",
        "REN README.TXT HELLO.COM",
        "REN README.TXT RENAMED.TXT",
        "DEL RENAMED.TXT",
        "DIR",
    ]
    output, disk = run_qemu(image, qemu, commands)
    assert "Destino ja existe ou origem protegida." in output, output
    listing = output[output.rfind("Directory of"):]
    assert "TEMP" not in listing and "README.TXT" not in listing, output
    assert find_entry(
        disk[ROOT_LBA * SECTOR_SIZE:40 * SECTOR_SIZE], b"\xE5ENAMED TXT", deleted=True
    ) is not None, "renamed file deletion missing"
    check_fat_mirrors(disk)


def check_directory_growth(image, qemu):
    commands = ["MD BIGDIR", "CD BIGDIR"]
    commands.extend(
        "ECHO x >F{:02d}.TXT".format(index) for index in range(1, 19)
    )
    commands.append("DIR F*.TXT")
    commands.extend("DEL F{:02d}.TXT".format(index) for index in range(1, 15))
    commands.extend(["CD ..", "RD BIGDIR", "DIR"])
    output, disk = run_qemu(image, qemu, commands)
    assert "F18.TXT" in output, output
    assert "BIGDIR" in output, output

    fat = check_fat_mirrors(disk)
    root = disk[ROOT_LBA * SECTOR_SIZE:40 * SECTOR_SIZE]
    directory_entry = find_entry(root, b"BIGDIR     ")
    assert directory_entry is not None, root
    cluster = struct.unpack_from("<H", directory_entry, 26)[0]
    next_cluster = fat12_entry(fat, cluster)
    assert 2 <= next_cluster < 0xFF8, next_cluster
    assert fat12_entry(fat, next_cluster) >= 0xFF8

    directory = bytearray()
    for cluster in (cluster, next_cluster):
        offset = (DATA_LBA + cluster - 2) * SECTOR_SIZE
        directory.extend(disk[offset:offset + SECTOR_SIZE])
    entries = [
        directory[offset:offset + 11]
        for offset in range(0, len(directory), 32)
        if directory[offset] not in (0, 0xE5)
    ]
    assert len(entries) == 6, entries
    assert b"F15     TXT" in entries, entries
    assert b"F18     TXT" in entries, entries


def check_program_return(image, qemu):
    output, _ = run_qemu(image, qemu, ["HELLO", "MZHELLO", "DIR"])
    assert "Hello from HELLO.COM!" in output, output
    assert "Hello from MZ.EXE!" in output, output
    assert "Directory of" in output, output


def check_c_library(image, qemu):
    output, _ = run_qemu(image, qemu, ["MEMDEMO"])
    assert "calloc zerado: OK" in output, output
    assert "vetor[4] = 500" in output, output
    assert "malloc/free/coalescing: OK" in output, output


def check_batch_execution(image, qemu):
    output, _ = run_qemu(image, qemu, ["BATCH ONE TWO"])
    assert "AUTOEXEC READY" in output, output
    assert "BATCH START" in output, output
    assert "BATCH ARG ONE TWO" in output, output
    assert "CHILD BATCH NESTED" in output, output
    assert "BATCH AFTER CALL ONE TWO" in output, output
    assert "BATCH SHIFT TWO" in output, output
    assert "Hello from HELLO.COM!" in output, output
    assert "Hello from MZ.EXE!" in output, output
    assert "BATCH END" in output, output


def check_path_search(image, qemu):
    output, _ = run_qemu(
        image, qemu, ["PATH BIN", "PATHONLY", "PATHBAT", "PATH", "DIR"]
    )
    assert "Hello from PATHONLY.COM!" in output, output
    assert "PATH BATCH" in output, output
    assert "PATH=BIN" in output, output
    assert "README.TXT" in output, output


def check_output_redirection(image, qemu):
    commands = [
        "DIR > LIST.TXT",
        "ECHO redirected > ECHO.TXT",
    ]
    output, disk = run_qemu(image, qemu, commands)
    fat = check_fat_mirrors(disk)
    root = disk[ROOT_LBA * SECTOR_SIZE:40 * SECTOR_SIZE]
    listing = read_fat_file(disk, fat, root, b"LIST    TXT")
    echo = read_fat_file(disk, fat, root, b"ECHO    TXT")
    assert b"README.TXT" in listing, listing
    assert b"REDIRECTED" in echo, echo


def check_wildcard_directory(image, qemu):
    output, _ = run_qemu(image, qemu, ["DIR *.COM", "DIR B*.BAT"])
    listings = output.split("Directory of")
    assert len(listings) >= 3, output
    com_listing, batch_listing = listings[-2:]
    assert "HELLO.COM" in com_listing, output
    assert "README.TXT" not in com_listing, output
    assert "BATCH.BAT" in batch_listing, output
    assert "CHILD.BAT" not in batch_listing, output


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: integration.py IMAGE QEMU")
    image, qemu = sys.argv[1:]
    check_file_api(image, qemu)
    check_copy_command(image, qemu)
    check_shell_file_commands(image, qemu)
    check_directory_growth(image, qemu)
    check_program_return(image, qemu)
    check_c_library(image, qemu)
    check_batch_execution(image, qemu)
    check_path_search(image, qemu)
    check_output_redirection(image, qemu)
    check_wildcard_directory(image, qemu)
    print("DOS16 integration tests passed")


if __name__ == "__main__":
    main()
