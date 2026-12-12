/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <string.h>

/* Each run covers exactly one row or part of one. Use memcpy for unaligned
 * colours; the cache is a byte array owned by the application. */
int bmx_ui_cache_pack(uint8_t *cache, int capacity, const uint8_t *src, int pitch, int w, int h) {
    int used = 0;
    if (!cache || !src || w <= 0 || w > 65535 || h <= 0 || pitch < 2*w) return 0;
    for (int y = 0; y < h; ++y, src += pitch) {
        for (int x = 0; x < w;) {
            uint16_t pixel;
            memcpy(&pixel, src + 2*x, 2);
            int start = x++;
            while (x < w) {
                uint16_t next;
                memcpy(&next, src + 2*x, 2);
                if (next != pixel) break;
                ++x;
            }
            if (capacity - used < 4) return 0;
            uint16_t length = x-start;
            memcpy(cache+used, &length, 2);
            memcpy(cache+used+2, &pixel, 2);
            used += 4;
        }
    }
    return used;
}

int bmx_ui_cache_unpack(const uint8_t *cache, int bytes, uint8_t *dst, int pitch, int w, int h) {
    if (!cache || !dst || w <= 0 || w > 65535 || h <= 0 || pitch < 2*w) return 0;
    for (int y = 0; y < h; ++y, dst += pitch) {
        uint8_t *p = dst;
        int remaining = w;
        while (remaining) {
            uint16_t length, pixel;
            if (bytes < 4) return 0;
            memcpy(&length, cache, 2);
            memcpy(&pixel, cache+2, 2);
            if (!length || length > remaining) return 0;
            cache += 4;
            bytes -= 4;
            remaining -= length;
            uint32_t pair = pixel * 0x10001u;
            if ((uintptr_t)p & 2) {
                memcpy(p,&pixel,2);
                p += 2;
                --length;
            }
            /* Write eight pixel pairs per branch on long solid spans. */
            while (length >= 16) {
                memcpy(p, &pair, 4);
                memcpy(p+4, &pair, 4);
                memcpy(p+8, &pair, 4);
                memcpy(p+12, &pair, 4);
                memcpy(p+16, &pair, 4);
                memcpy(p+20, &pair, 4);
                memcpy(p+24, &pair, 4);
                memcpy(p+28, &pair, 4);
                p += 32;
                length -= 16;
            }
            while (length >= 2) {
                memcpy(p,&pair,4);
                p += 4;
                length -= 2;
            }
            if (length) {
                memcpy(p,&pixel,2);
                p += 2;
            }
        }
    }
    return bytes == 0;
}

void bmx_ui_cache_copy(uint8_t *dst, const uint8_t *src, int pitch,
                       int x, int y, int width, int height) {
    size_t offset = (size_t)y * pitch + (size_t)x * 2;
    for (int row = 0; row < height; ++row, offset += pitch)
        memcpy(dst + offset, src + offset, (size_t)width * 2);
}

/* Replace a band of whole rows. Each run terminates at a row boundary.
 * Slide the suffix to the end of the existing budget before writing, so
 * even a growing band needs no temporary allocation. A failed rewrite
 * invalidates the entry. The caller still has the correctly drawn pixels. */
int bmx_ui_cache_patch(uint8_t *cache, int capacity, int used,
                       const uint8_t *src, int pitch, int w, int h,
                       int top, int rows) {
    if (!cache || !src || used <= 0 || used > capacity || w <= 0 || w > 65535 ||
        pitch < 2*w || top < 0 || rows <= 0 || h <= 0 || top > h - rows) return 0;
    int pos = 0, start = 0;
    for (int y = 0; y < top + rows; ++y) {
        if (y == top) start = pos;
        int left = w;
        while (left) {
            uint16_t length;
            if (used - pos < 4) return 0;
            memcpy(&length, cache + pos, 2);
            if (!length || length > left) return 0;
            pos += 4;
            left -= length;
        }
    }
    int tail = used - pos;
    memmove(cache + capacity - tail, cache + pos, tail);
    int n = bmx_ui_cache_pack(cache + start, capacity - tail - start,
                              src + (size_t)top * pitch, pitch, w, rows);
    if (!n) return 0;
    memmove(cache + start + n, cache + capacity - tail, tail);
    return start + n + tail;
}
