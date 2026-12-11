# Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
"""Stage the pinned upstream LVGL sources and the comparison in a scratch directory."""
import argparse
from pathlib import Path
import shutil
import struct
import sys

here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("lvgl", type=Path, help="unpacked upstream LVGL v9.3.0")
parser.add_argument("stage", type=Path, help="empty build directory")
parser.add_argument("--coverage", action="store_true", help="stage the four-bit coverage quality comparison")
args = parser.parse_args()
stage = args.stage.resolve()
stage.mkdir(exist_ok=True, parents=True)
if any(stage.iterdir()):
    parser.error("use an empty build directory")
for name in ("korvo_strip_benchmark_core.bmx", "ui_frame_benchmark_core.bmx", "korvo_scanout_strip.c"):
    shutil.copy(here.parent / name, stage)
for name in ("compare.bmx", "lv_common.bmx", "dashboard.c", "lv_conf.h"):
    shutil.copy(here / name, stage)
up = stage / "lvgl"
shutil.copytree(args.lvgl / "src", up / "src")
for name in ("lvgl.h", "lvgl_private.h", "lv_version.h"):
    shutil.copy(args.lvgl / name, up)
sources = sorted((up / "src").rglob("*.c"))
(stage / "lv_sources.bmx").write_text("SuperStrict\n" + "".join(
    f'Import "{p.relative_to(stage)}"\n' for p in sources))

# Expand the same 5x8 Spleen bitmap at build time to LVGL's native 1bpp format.
font = here.parents[2] / "drivers.mod/display.mod/fonts.mod/spleen.mod/size5x8.mod"
shutil.copy(font / "FONT-LICENSE.txt", stage)
data = (font / "spleen5x8.ebf").read_bytes()
records, bitmaps = struct.unpack_from("<II", data, 24)
out = ['#include "lvgl/lvgl.h"']
if args.coverage:
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(here.parents[2] / "tools"))
    from coveragefont import convert

for scale in (3, 4):
    if args.coverage:
        source = (font.parent / "size32x64.mod/spleen32x64.ebf").read_bytes()
        data = convert(source, 5*scale, 8*scale, 4, scale)
        (stage / f"spleen{scale}.ebf").write_bytes(data)
        records, bitmaps = struct.unpack_from("<II", data, 24)
    bpp = 4 if args.coverage else 1
    bits, descriptors = [], ["{0}"]
    for c in range(32, 127):
        code, offset, w, h, x, y, advance, stride, size = struct.unpack_from(
            "<IIBBbbBBH", data, records + (c - 32) * 16)
        assert code == c
        zoom = 1 if args.coverage else scale
        fields = (len(bits), advance * zoom * 16, w * zoom, h * zoom, x * zoom, y * zoom)
        descriptors.append("{" + ", ".join(map(str, fields)) + "}")
        rows = []
        for row in range(h):
            first = bitmaps + offset + row*stride
            packed = "".join(f"{byte:08b}" for byte in data[first:first+stride])
            expanded = "".join(packed[i:i+bpp]*zoom for i in range(0,w*bpp,bpp))
            rows.extend([expanded]*zoom)
        glyph = "".join(rows)
        for i in range(0, len(glyph), 8):
            bits.append(int(glyph[i:i + 8].ljust(8, "0"), 2))

    bitmap = ",".join(map(str, bits))
    glyphs = ",\n".join(descriptors)
    out.append(f"""
static const uint8_t bits{scale}[] = {{ {bitmap} }};
static const lv_font_fmt_txt_glyph_dsc_t glyphs{scale}[] = {{ {glyphs} }};
static const lv_font_fmt_txt_cmap_t map{scale} = {{
    .range_start=32, .range_length=95, .glyph_id_start=1, .type=LV_FONT_FMT_TXT_CMAP_FORMAT0_TINY
}};
static const lv_font_fmt_txt_dsc_t desc{scale} = {{
    .glyph_bitmap=bits{scale}, .glyph_dsc=glyphs{scale}, .cmaps=&map{scale}, .cmap_num=1, .bpp={bpp}
}};
static const lv_font_t font{scale} = {{
    .get_glyph_dsc=lv_font_get_glyph_dsc_fmt_txt, .get_glyph_bitmap=lv_font_get_bitmap_fmt_txt,
    .line_height={8 * scale}, .base_line={scale}, .dsc=&desc{scale}
}};""")
(stage / "spleen.inc").write_text("\n".join(out) + "\n")

if args.coverage:
    shutil.copy(here / "coverage.bmx", stage)
