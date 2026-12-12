/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <string.h>

/* Each run covers exactly one row or part of one. Use memcpy for unaligned
 * colours; the cache is a byte array owned by the application. */
int home_pack(uint8_t *cache, int capacity, const uint8_t *src, int pitch, int w, int h) {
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

int home_unpack(const uint8_t *cache, int bytes, uint8_t *dst, int pitch, int w, int h) {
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
