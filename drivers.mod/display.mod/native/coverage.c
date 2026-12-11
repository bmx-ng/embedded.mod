/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <math.h>
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

/* All clips reaching the scan converters are half-open physical buffer bounds. */
typedef struct { uint8_t *pixels; int stride, format; uint32_t color; } ink;

static inline unsigned mix(unsigned dst, unsigned src, unsigned a) {
    return (src * a + dst * (255 - a) + 127) / 255;
}
static inline void plot(ink pen, int x, int y, unsigned a) {
    if (!a) return;
    uint8_t *p = pen.pixels + (size_t)y * pen.stride;
    unsigned r = pen.color >> 16 & 255, g = pen.color >> 8 & 255, b = pen.color & 255;
    if (pen.format == 1) {
        if (a < 128) return;
        uint8_t mask = 128u >> (x & 7);
        if (pen.color) p[x/8] |= mask; else p[x/8] &= (uint8_t)~mask;
    } else if (pen.format == 3) {
        p += (size_t)x * 3;
        p[0] = a == 255 ? r : mix(p[0], r, a);
        p[1] = a == 255 ? g : mix(p[1], g, a);
        p[2] = a == 255 ? b : mix(p[2], b, a);
    } else {
        p += (size_t)x * 2;
        int lo = pen.format == 4, hi = 1-lo;

        if (a != 255) {
            unsigned old = p[lo] | p[hi] << 8;
            unsigned dr = old >> 11, dg = old >> 5 & 63, db = old & 31;
            r = mix((dr << 3) | (dr >> 2), r, a);
            g = mix((dg << 2) | (dg >> 4), g, a);
            b = mix((db << 3) | (db >> 2), b, a);
        }
        unsigned rgb = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3);
        p[lo] = (uint8_t)rgb;
        p[hi] = rgb >> 8;
    }
}

/* Common UI text has a single backdrop per glyph. Cache its four-bit ramp
 * on the stack. Other backdrop colours still blend against the actual pixel. */
static uint16_t text565(uint16_t dst, uint32_t src, unsigned level) {
    unsigned dr = dst >> 11, dg = dst >> 5 & 63, db = dst & 31;
    unsigned a = level * 17;
    unsigned r = mix((dr << 3) | (dr >> 2), src >> 16 & 255, a);
    unsigned g = mix((dg << 2) | (dg >> 4), src >> 8 & 255, a);
    unsigned b = mix((db << 3) | (db >> 2), src & 255, a);
    return (uint16_t)((r >> 3) << 11 | (g >> 2) << 5 | (b >> 3));
}

/* For aligned RGB565 surfaces, each pixel takes one 16-bit load or store.
 * memcpy preserves aliasing rules for managed byte arrays and external RAM. */
static inline void nibble565(uint8_t *dst, unsigned level, uint32_t color,
        uint16_t solid, int *backdrop, uint16_t *ramp) {
    if (!level) return;
    uint16_t result = solid;
    dst = __builtin_assume_aligned(dst, 2);
    if (level < 15) {
        uint16_t old;
        memcpy(&old, dst, sizeof(old));
        if (*backdrop < 0) {
            *backdrop = old;
            for (int i = 1; i < 15; ++i) ramp[i] = text565(old, color, i);
        }
        result = old == *backdrop ? ramp[level] : text565(old, color, level);
    }
    memcpy(dst, &result, sizeof(result));
}

static void text_mask565(ink pen, const uint8_t *mask, int pitch, int x, int y,
        int left, int top, int right, int bottom) {
    uint16_t ramp[16];
    int backdrop = -1;
    uint16_t solid = text565(0, pen.color, 15);
    for (int py = top; py < bottom; ++py) {
        int px = left;
        const uint8_t *src = mask + (size_t)(py-y)*pitch + (left-x)/2;
        uint8_t *dst = pen.pixels + (size_t)py*pen.stride + (size_t)left*2;
        if ((px-x) & 1) {
            nibble565(dst, *src++ & 15, pen.color, solid, &backdrop, ramp);
            ++px;
            dst += 2;
        }
        for (; px+1 < right; px += 2, dst += 4) {
            unsigned pair = *src++;
            if (!pair) continue;
            nibble565(dst, pair >> 4, pen.color, solid, &backdrop, ramp);
            nibble565(dst+2, pair & 15, pen.color, solid, &backdrop, ramp);
        }
        if (px < right) nibble565(dst, *src >> 4, pen.color, solid, &backdrop, ramp);
    }
}

void bmx_coverage_mask(uint8_t *p, int stride, int fmt, uint32_t color, const uint8_t *mask,
        int pitch, int bits, int scale, int x, int y, int left, int top, int right, int bottom) {
    ink pen = {p, stride, fmt, color};
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
    if (fmt == 2 && bits == 4 && scale == 1 && !(((uintptr_t)p | (unsigned)stride) & 1)) {
        text_mask565(pen, mask, pitch, x, y, left, top, right, bottom);
        return;
    }
#endif
    int maximum = (1 << bits) - 1;
    for (int py = top; py < bottom; ++py) {
        const uint8_t *row = mask + (size_t)((py-y)/scale) * pitch;
        for (int px = left; px < right; ++px) {
            int bit = ((px-x)/scale)*bits;
            unsigned level = (row[bit/8] >> (8-bits-(bit&7))) & maximum;
            plot(pen, px, py, level * (255 / maximum));
        }
    }
}

static inline void swap(int *a, int *b) { int tmp = *a; *a = *b; *b = tmp; }

void bmx_coverage_line(uint8_t *p, int stride, int fmt, uint32_t color, int left, int top,
        int right, int bottom, int x0, int y0, int x1, int y1) {
    ink pen = {p, stride, fmt, color};
    int64_t dx = (int64_t)x1-x0, dy = (int64_t)y1-y0;
    int steep = llabs(dy) > llabs(dx);
    if (steep) {
        swap(&x0, &y0); swap(&x1, &y1);
        swap(&left, &top); swap(&right, &bottom);
    }
    if (x0 > x1) { swap(&x0, &x1); swap(&y0, &y1); }
    int first = x0 > left ? x0 : left;
    if (first >= right || first > x1) return;
    uint32_t run = (uint32_t)x1 - (uint32_t)x0;
    int direction = y0 > y1 ? -1 : 1;
    uint32_t rise = (uint32_t)llabs((int64_t)y1-y0);
    /* Seed both accumulators at the clip boundary, so a strip has the same
       coverage as the corresponding piece of the complete line. */
    uint64_t travel = (uint64_t)((uint32_t)first-(uint32_t)x0)*rise;
    if (!run) run = 1;
    int64_t y = y0 + direction*(int64_t)(travel/run);
    uint64_t fraction = (travel%run)*255 + run/2;
    unsigned a = fraction/run;
    uint64_t error = fraction%run;
    uint64_t delta = (uint64_t)rise*255;
    unsigned step = delta/run;
    unsigned remainder = delta%run;
    for (int x = first; x < right && x <= x1; ++x) {
        if (y >= top && y < bottom)
            plot(pen, steep ? (int)y : x, steep ? x : (int)y, 255-a);
        int64_t neighbor = y+direction;
        if (a && neighbor >= top && neighbor < bottom)
            plot(pen, steep ? (int)neighbor : x, steep ? x : (int)neighbor, a);
        error += remainder;
        a += step;
        if (error >= run) { error -= run; ++a; }
        if (a >= 255) { a -= 255; y += direction; }
    }
}

static int64_t min64(int64_t a, int64_t b) { return a < b ? a : b; }
static int64_t max64(int64_t a, int64_t b) { return a > b ? a : b; }

/* Correct the rounded float seed to the exact last integer pixel. */
static int64_t extent(int64_t square) {
    int64_t x = (int64_t)sqrtf((float)square);
    while (x*x > square) --x;
    while ((x+1)*(x+1) <= square) ++x;
    return x;
}

static void solid_span(ink pen, int left, int end, int y, uint16_t packed) {
    if (pen.format == 2 || pen.format == 4) {
        uint8_t *row = pen.pixels + (size_t)y*pen.stride + (size_t)left*2;
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
        if (!((uintptr_t)row & 1)) {
            row = __builtin_assume_aligned(row, 2);
            for (int x = left; x < end; ++x, row += 2)
                memcpy(row, &packed, sizeof(packed));
            return;
        }
#endif
        for (int x = left; x < end; ++x, row += 2) {
            row[0] = (uint8_t)packed;
            row[1] = packed >> 8;
        }
    } else {
        for (int x = left; x < end; ++x) plot(pen, x, y, 255);
    }
}

void bmx_coverage_arc(uint8_t *p, int stride, int fmt, uint32_t color, int left, int top,
        int right, int bottom, int cx, int cy, int radius, int start, int sweep, int width) {
    ink pen = {p, stride, fmt, color};
    int full = sweep >= 360 || sweep <= -360;
    double angle = (start % 360) * 0.017453292519943295;
    if (sweep < 0 && !full) { angle += sweep*0.017453292519943295; sweep = -sweep; }
    double end = angle + (sweep%360)*0.017453292519943295;
    /* Signed distance to the two radial edges in 16.16 pixel units. */
    int sx = (int)lround(cos(angle)*65536), sy = (int)lround(sin(angle)*65536);
    int ex = (int)lround(cos(end)*65536), ey = (int)lround(sin(end)*65536);
    uint16_t packed = text565(0, color, 15);
    if (fmt == 4) packed = (uint16_t)(packed << 8 | packed >> 8);
    int64_t ro = radius, ri = radius-width;
    int64_t outer_edge = ro*(ro+1), outer_solid = ro*(ro-1);
    int64_t inner_edge = ri*(ri-1), inner_solid = ri*(ri+1);
    int y0 = (int)max64(top,(int64_t)cy-radius), y1 = (int)min64(bottom,(int64_t)cy+radius+1);
    for (int y = y0; y < y1; ++y) {
        int64_t dy = (int64_t)y-cy, yy = dy*dy;
        int64_t outside = extent(outer_edge-yy);
        int64_t hole = ri && inner_edge >= yy ? extent(inner_edge-yy) : -1;
        for (int half = 0; half < (hole >= 0 ? 2 : 1); ++half) {
            int64_t lo = half ? hole+1 : -outside;
            int64_t hi = !half && hole >= 0 ? -hole-1 : outside;
            int first = (int)min64(right,max64(left,(int64_t)cx+lo));
            int limit = (int)max64(left,min64(right,(int64_t)cx+hi+1));
            int solid = first;
            int64_t dx = (int64_t)first-cx;
            int64_t from = sx*dy-sy*dx, to = ey*dx-ex*dy;
            for (int x = first; x < limit; ++x, ++dx, from -= sy, to += ey) {
                int64_t edge = full ? 65536 : 32768 + (sweep <= 180 ? min64(from,to) : max64(from,to));
                int64_t rr = dx*dx+yy;
                if (edge >= 65536 && rr <= outer_solid && (!ri || rr > inner_solid)) continue;
                if (solid < x) solid_span(pen,solid,x,y,packed);
                solid = x+1;
                if (edge <= 0) continue;
                unsigned a = (unsigned)((min64(edge,65536)*255+32768)>>16);
                if (rr > outer_solid || (ri && rr <= inner_solid)) {
                    float d = sqrtf((float)rr);
                    float coverage = rr > outer_solid ? (radius-d)+0.5f : (d-ri)+0.5f;
                    unsigned radial = coverage <= 0 ? 0 : (unsigned)(coverage*255+0.5f);
                    if (radial < a) a = radial;
                }
                plot(pen,x,y,a);
            }
            if (solid < limit) solid_span(pen,solid,limit,y,packed);
        }
    }
}

void bmx_coverage_polyline(uint8_t *pixels, int stride, int format, uint32_t color,
        int left, int top, int right, int bottom, const int32_t *xs, const int32_t *ys,
        int count, int offset_x, int offset_y) {
    for (int i = 1; i < count; ++i)
        bmx_coverage_line(pixels,stride,format,color,left,top,right,bottom,
            xs[i-1]+offset_x,ys[i-1]+offset_y,xs[i]+offset_x,ys[i]+offset_y);
}
