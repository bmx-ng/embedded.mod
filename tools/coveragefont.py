"""Area-filter a full-cell EBF1 font into a smaller ASCII EBF2 coverage font."""
import argparse
import struct
from pathlib import Path

RECORD = struct.Struct("<IIBBbbBBH")


def convert(source, width, height, bits, descent):
    if source[:4] != b"EBF1" or bits not in (2, 4):
        raise ValueError("expected a mono EBF1 source and 2 or 4 coverage bits")
    if not (1 <= width <= 255 and 1 <= height <= 255 and 0 <= descent <= min(128, height)):
        raise ValueError("invalid cell metrics")
    count = struct.unpack_from("<I", source, 8)[0]
    records, bitmaps = struct.unpack_from("<II", source, 24)
    descriptors, masks = bytearray(), bytearray()
    pitch = (width * bits + 7) // 8
    levels = (1 << bits) - 1
    source_height = struct.unpack_from("<H", source, 16)[0]
    source_descent = struct.unpack_from("<h", source, 14)[0]
    for i in range(count):
        cp, offset, w, h, x, y, advance, stride, size = RECORD.unpack_from(source, records + i*16)
        if not 32 <= cp <= 126:
            continue
        if (w, h, x, y) != (advance, source_height, 0, -source_descent) or width > w or height > h:
            raise ValueError("source must use full glyph cells at least as large as the output")
        glyph = source[bitmaps+offset:bitmaps+offset+size]
        out = bytearray(pitch * height)
        for oy in range(height):
            for ox in range(width):
                area = 0
                for sy in range(oy*h//height, ((oy+1)*h+height-1)//height):
                    dy = min((oy+1)*h,(sy+1)*height) - max(oy*h,sy*height)
                    for sx in range(ox*w//width, ((ox+1)*w+width-1)//width):
                        if glyph[sy*stride+sx//8] & (128 >> (sx%8)):
                            area += dy * (min((ox+1)*w,(sx+1)*width) - max(ox*w,sx*width))
                level = (area * levels + w*h//2) // (w*h)
                bit = ox*bits
                out[oy*pitch+bit//8] |= level << (8-bits-bit%8)
        descriptors.extend(RECORD.pack(cp,len(masks),width,height,0,-descent,width,pitch,len(out)))
        masks.extend(out)
    if len(descriptors) != 95*16:
        raise ValueError("source needs the printable ASCII range")
    header = struct.pack("<4sHHIhhHHIII", b"EBF2",2,bits,95,height-descent,descent,
                         height,16,63,32,32+len(descriptors))
    return header + descriptors + masks


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    for name in ("width", "height", "descent"):
        parser.add_argument("--"+name, type=int, required=True)
    parser.add_argument("--bits", type=int, choices=(2,4), default=4)
    args = parser.parse_args()
    args.output.write_bytes(convert(args.source.read_bytes(),args.width,args.height,args.bits,args.descent))
