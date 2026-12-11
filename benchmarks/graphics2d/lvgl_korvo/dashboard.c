/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include "lvgl/lvgl.h"
#include "spleen.inc"
#include "esp_timer.h"
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if LVGL_VERSION_MAJOR != 9 || LVGL_VERSION_MINOR != 3 || LVGL_VERSION_PATCH != 0
#error Benchmark expects LVGL 9.3.0
#endif

/* The paired runs change only the native RGB565 fill callback. Count successful
   PPA submissions so an unavailable accelerator cannot pass as hardware-on. */
typedef int32_t fill_fn(uint8_t *, int32_t, int32_t, int32_t, int32_t, int32_t,
                        int32_t, int32_t, uint32_t);
extern fill_fn bmx_embedded_display_accelerate_fill_rgb565;
extern void bmx_embedded_display_set_fill_rgb565_accelerator(fill_fn *);
static int32_t completed_fills;

/* Read by the optional software-only profiling launcher. */
extern void korvo_profile_report(void) __attribute__((weak));
int korvo_profile_installed(void) {
    return korvo_profile_report != NULL;
}

int korvo_probes_enabled;
void korvo_enable_probes(int enabled) {
    korvo_probes_enabled = enabled;
}

static int32_t counted_fill(uint8_t *dst, int32_t stride, int32_t bw, int32_t bh,
                            int32_t x, int32_t y, int32_t w, int32_t h, uint32_t color) {
    int32_t ok = bmx_embedded_display_accelerate_fill_rgb565(dst, stride, bw, bh, x, y, w, h, color);
    if (ok) ++completed_fills;
    return ok;
}

void korvo_set_hw_fills(int32_t enabled) {
    completed_fills = 0;
    bmx_embedded_display_set_fill_rgb565_accelerator(enabled ? counted_fill : NULL);
}

int32_t korvo_completed_fills(void) {
    return completed_fills;
}

typedef struct {
    int x, y, w, h;
} box_t;
static lv_display_t *display;
static lv_obj_t *arc, *value_label, *bar, *chart, *lamps[3], *status_labels[3];
static lv_chart_series_t *series;
static lv_point_precise_t ticks[11][2];
static int32_t values[64], count;
static bool lit[3];
static int32_t *xs, *ys, *ws, *hs, regions, final_flushes;
static uint8_t *back;

static void flushed(lv_display_t *d, const lv_area_t *a, uint8_t *pixels) {
    if (regions >= 64 || pixels != back || a->x1 < 0 || a->x2 >= 800 || a->y1 < 0 || a->y2 >= 480)
        abort();
    xs[regions] = a->x1;
    ys[regions] = a->y1;
    ws[regions] = lv_area_get_width(a);
    hs[regions++] = lv_area_get_height(a);
    final_flushes += lv_display_flush_is_last(d);
    lv_display_flush_ready(d);
}

static void place(lv_obj_t *o, box_t b) {
    lv_obj_set_pos(o, b.x, b.y);
    lv_obj_set_size(o, b.w, b.h);
}

static lv_obj_t *label(box_t b, const char *s, uint32_t color, const lv_font_t *font) {
    lv_obj_t *o = lv_label_create(lv_screen_active());
    lv_label_set_text(o, s);
    lv_obj_set_style_text_font(o, font, 0);
    lv_obj_set_style_text_color(o, lv_color_hex(color), 0);
    place(o, b);
    return o;
}

static void surface(lv_obj_t *o, uint32_t fill, uint32_t edge, int radius) {
    lv_obj_set_style_bg_color(o, lv_color_hex(fill), 0);
    lv_obj_set_style_bg_opa(o, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(o, radius, 0);
    lv_obj_set_style_border_width(o, 1, 0);
    lv_obj_set_style_border_color(o, lv_color_hex(edge), 0);
}

static void lamp_color(int i) {
    lv_obj_set_style_bg_color(lamps[i], lv_color_hex(lit[i] ? 0x20b8ea : 0x26323d), 0);
    lv_obj_set_style_text_color(status_labels[i], lv_color_hex(lit[i] ? 0xeaffff : 0xe8edf2), 0);
    lv_obj_set_style_border_color(lamps[i], lv_color_hex(lit[i] ? 0x8dd8ff : 0x71818e), 0);
}

static uint32_t clock_ms(void) {
    return (uint32_t)(esp_timer_get_time() / 1000);
}

/* Preorder positions supplied by RecordBounds from the actual retained layout. */
enum {
    TITLE = 1, FIRST_STATUS = 3, GAUGE_TITLE = 8, GAUGE = 9, HISTORY_TITLE = 11,
    HISTORY = 12, PROGRESS = 13, METRICS_TITLE = 15, METRICS_NOTE = 16, FOOTER = 17
};

void korvo_lv_setup(uint8_t *pixels, const int32_t *bounds) {
    box_t b[18];
    for (int i = 0; i < 18; i++)
        b[i] = (box_t){bounds[i * 4], bounds[i * 4 + 1], bounds[i * 4 + 2], bounds[i * 4 + 3]};
    if (!display) {
        lv_init();
        lv_tick_set_cb(clock_ms);
        display = lv_display_create(800, 480);
        lv_display_set_color_format(display, LV_COLOR_FORMAT_RGB565);
        lv_display_set_flush_cb(display, flushed);
    }
    lv_display_set_buffers(display, pixels, NULL, 800 * 480 * 2, LV_DISPLAY_RENDER_MODE_DIRECT);
    lv_obj_t *root = lv_screen_active();
    lv_obj_clean(root);
    lv_obj_remove_style_all(root);
    lv_obj_remove_flag(root, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_color(root, lv_color_hex(0x0b1119), 0);
    lv_obj_set_style_bg_opa(root, LV_OPA_COVER, 0);
    label(b[TITLE], "Graphics2D UI frame benchmark", 0x5ccfff, &font4);
    const char *names[] = {"Network", "Sensor", "Storage"};
    for (int i = 0; i < 3; i++) {
        box_t s = b[FIRST_STATUS + i];
        const int size = LV_MIN(42, s.h - 8);
        lamps[i] = lv_obj_create(root);
        lv_obj_remove_style_all(lamps[i]);
        place(lamps[i], (box_t){s.x + 4, s.y + (s.h - size) / 2, size, size});
        surface(lamps[i], 0x20b8ea, 0x8dd8ff, LV_RADIUS_CIRCLE);
        lit[i] = true;
        status_labels[i] = label(
            (box_t){s.x + 4 + size + 12, s.y + (s.h - 24) / 2, 15 * (int)strlen(names[i]), 24},
            names[i], 0xeaffff, &font3);
    }
    label(b[GAUGE_TITLE], "SYSTEM LOAD", 0xffd84a, &font3);
    const box_t g = b[GAUGE];
    const int diameter = LV_MIN(g.w - 8, g.h - 8 - 24), radius = LV_MAX(diameter / 2 - 10, 4);
    const int cx = g.x + g.w / 2, cy = g.y + 4 + diameter / 2;
    arc = lv_arc_create(root);
    lv_obj_remove_style_all(arc);
    place(arc, (box_t){cx - radius, cy - radius, radius * 2, radius * 2});
    lv_arc_set_bg_angles(arc, 135, 405);
    lv_arc_set_range(arc, 0, 100);
    lv_arc_set_value(arc, 48);
    lv_obj_set_style_arc_width(arc, 8, LV_PART_MAIN);
    lv_obj_set_style_arc_width(arc, 8, LV_PART_INDICATOR);
    lv_obj_set_style_arc_color(arc, lv_color_hex(0x26323d), LV_PART_MAIN);
    lv_obj_set_style_arc_color(arc, lv_color_hex(0x20b8ea), LV_PART_INDICATOR);
    for (int i = 0; i <= 10; i++) {
        double a = (135 + 27 * i) * 3.141592653589793 / 180;
        int reach = radius + 10;
        for (int j = 0; j < 2; j++) {
            ticks[i][j].x = reach + lround(cos(a) * (reach - 2 + j * 2));
            ticks[i][j].y = reach + lround(sin(a) * (reach - 2 + j * 2));
        }
        lv_obj_t *line = lv_line_create(root);
        lv_line_set_points(line, ticks[i], 2);
        lv_obj_set_pos(line, cx - reach, cy - reach);
        lv_obj_set_style_line_color(line, lv_color_hex(0x71818e), 0);
        lv_obj_set_style_line_width(line, 1, 0);
    }
    value_label = label((box_t){cx - 32, cy - 12, 64, 24}, "48%", 0xe8edf2, &font3);
    lv_obj_set_style_text_align(value_label, LV_TEXT_ALIGN_CENTER, 0);
    label((box_t){cx - 52, g.y + g.h - 28, 105, 24}, "Current", 0xe8edf2, &font3);
    label(b[HISTORY_TITLE], "RECENT SAMPLES", 0xffd84a, &font3);
    chart = lv_chart_create(root);
    lv_obj_remove_style_all(chart);
    place(chart, b[HISTORY]);
    surface(chart, 0x26323d, 0x71818e, 4);
    lv_obj_set_style_pad_all(chart, 3, 0);
    lv_chart_set_type(chart, LV_CHART_TYPE_LINE);
    lv_chart_set_div_line_count(chart, 0, 0);
    lv_chart_set_axis_range(chart, LV_CHART_AXIS_PRIMARY_Y, 0, 100);
    lv_obj_set_style_line_width(chart, 1, LV_PART_ITEMS);
    lv_obj_set_style_size(chart, 0, 0, LV_PART_INDICATOR);
    count = 32;
    for (int i = 0; i < count; i++)
        values[i] = 30 + i % 14 * 4;
    lv_chart_set_point_count(chart, count);
    series = lv_chart_add_series(chart, lv_color_hex(0x20b8ea), LV_CHART_AXIS_PRIMARY_Y);
    lv_chart_set_series_ext_y_array(chart, series, values);
    bar = lv_bar_create(root);
    lv_obj_remove_style_all(bar);
    place(bar, (box_t){b[PROGRESS].x + 4, b[PROGRESS].y + 4, b[PROGRESS].w - 8, b[PROGRESS].h - 8});
    surface(bar, 0x26323d, 0x71818e, 4);
    lv_obj_set_style_bg_color(bar, lv_color_hex(0x20b8ea), LV_PART_INDICATOR);
    lv_obj_set_style_bg_opa(bar, LV_OPA_COVER, LV_PART_INDICATOR);
    lv_obj_set_style_radius(bar, 4, LV_PART_INDICATOR);
    lv_bar_set_value(bar, 48, LV_ANIM_OFF);
    label(b[METRICS_TITLE], "FRAME WORK", 0xffd84a, &font3);
    label(b[METRICS_NOTE], "Retained layout\nDirty regions\nPhysical present", 0xe8edf2, &font3);
    label(b[FOOTER], "Deterministic display-only dashboard workload", 0x9bd5ff, &font3);
}

void korvo_lv_apply(int c, int tick) {
    if (c == 2) {
        lv_obj_invalidate(lv_screen_active());
        return;
    }
    for (int i = 0; i < (c == 0 ? 1 : 3); i++) {
        lit[i] = !lit[i];
        lamp_color(i);
    }
    if (c == 0)
        return;
    int v = 15 + (tick * 17) % 80;
    lv_arc_set_value(arc, v);
    lv_label_set_text_fmt(value_label, "%d%%", v);
    lv_bar_set_value(bar, 100 - v, LV_ANIM_OFF);
    if (count == 64)
        memmove(values, values + 1, 63 * sizeof(values[0]));
    else
        lv_chart_set_point_count(chart, ++count);
    values[count - 1] = v;
    lv_chart_refresh(chart);
}

int korvo_lv_render(uint8_t *pixels, int force, int32_t *x, int32_t *y, int32_t *w, int32_t *h) {
    xs = x;
    ys = y;
    ws = w;
    hs = h;
    regions = final_flushes = 0;
    back = pixels;
    lv_display_set_buffers(display, back, NULL, 800 * 480 * 2, LV_DISPLAY_RENDER_MODE_DIRECT);
    if (force)
        lv_obj_invalidate(lv_screen_active());
    lv_refr_now(display);
    return final_flushes == 1 ? regions : -1;
}

/* Untimed, lossless capture of a verified scanout buffer over the board UART. */
#include <stdio.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
void korvo_dump_frame(const uint16_t *pixels, int mode) {
    printf("IMAGE,%d\n", mode);
    for (int y=0; y<480; ++y) {
        printf("ROW,");
        for (int x=0; x<800;) {
            uint16_t color = pixels[y*800+x];
            int count = 1;
            while (x+count<800 && pixels[y*800+x+count]==color) ++count;
            printf("%03x%04x", (unsigned)count, (unsigned)color);
            x += count;
        }
        puts("");
        if ((y & 7) == 7) vTaskDelay(1);
    }
    puts("ENDIMAGE");
}
