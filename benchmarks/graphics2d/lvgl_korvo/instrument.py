"""Instrument a disposable, already-built -O2 lvgl_korvo staging directory."""
import argparse
from pathlib import Path
import re
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("stage", type=Path)
parser.add_argument("--raster-only", action="store_true",
                    help="time only backing buffer calls and SW task execution")
args = parser.parse_args()
stage = args.stage.resolve()
here = Path(__file__).resolve().parent
if stage == here or not (stage / "lv_sources.bmx").exists():
    parser.error("expected the scratch copy created by prepare.py")
build, = (stage / ".bmx").glob("compare.release.esp32.riscv32.esp32_s31_korvo_1")
if "CONFIG_COMPILER_OPTIMIZATION_PERF=y" not in (build / "sdkconfig").read_text().splitlines():
    parser.error("build the original launcher at -O2 first")
changes = {}
header = stage / "profile_scope.h"


def insert(path, symbol, statement):
    """Match a definition only; fail before writing if upstream code changed."""
    s = changes.get(path, path.read_text())
    pattern = rf"^([\w *]+\b{symbol}\([^;{{}}]*\)\s*\{{)"
    s, n = re.subn(pattern, lambda m: m[0] + "\n    " + statement, s, flags=re.M)
    if n != 1:
        raise ValueError(f"{symbol} matched {n} definitions in {path}")
    changes[path] = s


def bmx(type_name, method, statement):
    symbol = "_" + type_name + "_" + method + r"(?:__\w+)?"
    files = [p for p in (build / "bcc").glob("module_*/module.c")
             if re.search(rf"^\w+[ *]+{symbol}\([^;{{}}]*\)\s*\{{", p.read_text(), re.M)]
    path, = files
    insert(path, symbol, statement)


def lv(rel, symbol, category):
    insert(stage / "lvgl/src" / rel, symbol, f"KORVO_SCOPE({category});")


bmx("embedded_ui_TUIContext", "Render", "KORVO_FRAME();")
if not args.raster_only:
    bmx("embedded_ui_TUISparkline", "Draw", "KORVO_SCOPE(K_CHART);")
    bmx("embedded_ui_TUILabel", "Draw", "KORVO_SCOPE(K_TEXT);")
    for method, category in {
        "DrawArc": "ARC", "DrawText": "TEXT", "DrawPolyline": "CHART",
        "FillCircle": "FILL", "FillRoundRect": "FILL", "FillRect": "FILL",
        "DrawRoundRect": "FILL", "DrawRect": "FILL",
    }.items():
        bmx("embedded_graphics2d_TEmbedded2DContext", method, f"KORVO_SCOPE(K_{category});")
for method, category in {
    "DrawArc": "ARC", "DrawMono1Mask": "TEXT", "DrawPolyline": "CHART",
    "FillCircle": "FILL", "FillRoundRect": "FILL", "FillRect": "FILL",
    "DrawRoundRect": "FILL", "DrawRect": "FILL",
}.items():
    bmx("embedded_drivers_display_TDisplayBuffer", method, f"KORVO_SCOPE(K_{category}_RASTER);")

if not args.raster_only:
    lv("widgets/chart/lv_chart.c", "draw_series_line", "K_CHART")
    lv("widgets/label/lv_label.c", "draw_main", "K_TEXT")
    lv("draw/lv_draw_label.c", "lv_draw_label", "K_TEXT")
    lv("draw/lv_draw_arc.c", "lv_draw_arc", "K_ARC")
    lv("draw/lv_draw_rect.c", "lv_draw_rect", "K_FILL")
sw = stage / "lvgl/src/draw/sw/lv_draw_sw.c"
insert(sw, "execute_drawing", """int category = K_OTHER;
    switch (t->type) {
        case LV_DRAW_TASK_TYPE_ARC: category = K_ARC_RASTER; break;
        case LV_DRAW_TASK_TYPE_LINE:
            if (korvo_profile_line_owner(((lv_draw_dsc_base_t *)t->draw_dsc)->obj))
                category = K_CHART_RASTER;
            break;
        case LV_DRAW_TASK_TYPE_LABEL:
        case LV_DRAW_TASK_TYPE_LETTER: category = K_TEXT_RASTER; break;
        case LV_DRAW_TASK_TYPE_FILL:
        case LV_DRAW_TASK_TYPE_BORDER: category = K_FILL_RASTER; break;
        default: break;
    }
    KORVO_SCOPE(category);""")
dashboard = stage / "dashboard.c"
insert(dashboard, "korvo_lv_render", "KORVO_FRAME();")
changes[dashboard] += """
int korvo_profile_line_owner(const void *obj) { return obj == chart; }
#include "profile_scope.c"
"""
insert(stage / "korvo_scanout_strip.c", "korvo_frame_hash", "korvo_profile_report();")
if header.exists():
    parser.error("already instrumented; use a fresh staging directory")
shutil.copy(here / header.name, header)
shutil.copy(here / "profile_scope.c", stage)
for path, s in changes.items():
    path.write_text(f'#include "{header}"\n' + s)
