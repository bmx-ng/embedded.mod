"""Decode and verify the three 800x480 RGB565 dashboard captures from a UART log."""
import argparse
from pathlib import Path
import struct
import zlib


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def decode(log, output):
    names = {0: "bitmap", 1: "coverage", 2: "lvgl"}
    expected, hashes, images = {}, {}, {}
    rows = None
    for line in log.splitlines():
        if line.startswith(("AA,", "LVGL,case=")):
            fields = dict(item.split("=", 1) for item in line.split(",")[1:])
            if fields["case"] == "full_redraw" and fields["sample"] == "6":
                expected[int(fields.get("enabled", 2))] = int(fields["hash"])
        elif line.startswith("IMAGE,"):
            mode = int(line[6:])
            if mode not in names or rows is not None:
                raise ValueError("unexpected image header")
            rows, digest = [], 2166136261
        elif rows is not None and line.startswith("ROW,"):
            data = line[4:]
            row = bytearray([0])  # PNG filter byte
            if len(data) % 7:
                raise ValueError("truncated RGB565 run")
            for pos in range(0, len(data), 7):
                count = int(data[pos:pos+3], 16)
                pixel = int(data[pos+3:pos+7], 16)
                if not count or len(row) + 3*count > 2401:
                    raise ValueError("invalid RGB565 run length")
                red, green, blue = pixel >> 11, pixel >> 5 & 63, pixel & 31
                row.extend(bytes((red << 3 | red >> 2, green << 2 | green >> 4,
                                  blue << 3 | blue >> 2)) * count)
                for _ in range(count):
                    digest = (digest ^ (pixel & 255)) * 16777619 & 0xffffffff
                    digest = (digest ^ (pixel >> 8)) * 16777619 & 0xffffffff
            if len(row) != 2401:
                raise ValueError("incomplete scanline")
            rows.append(row)
        elif line == "ENDIMAGE" and rows is not None:
            hashes[mode] = digest
            if len(rows) != 480:
                raise ValueError("frame differs from board hash")
            header = struct.pack(">IIBBBBB", 800, 480, 8, 2, 0, 0, 0)
            images[mode] = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                            + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))
            rows = None
    if rows is not None or images.keys() != names.keys():
        raise ValueError("missing dashboard capture")
    if any(hashes[mode] != expected.get(mode) for mode in names):
        raise ValueError("frame differs from board hash")
    output.mkdir(parents=True, exist_ok=True)
    for mode, png in images.items():
        (output / (names[mode] + ".png")).write_bytes(png)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    decode(args.log.read_text(errors="replace"), args.output)
