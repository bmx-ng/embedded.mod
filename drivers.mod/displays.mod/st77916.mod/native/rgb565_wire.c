/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <stddef.h>

#if defined(__GNUC__)
/* Permit aligned word access to byte storage without assuming its effective type. */
typedef uint32_t wire_word __attribute__((__may_alias__));
#endif

/* Pack a validated rectangle from the little-endian raster into the driver's
   distinct, tightly packed, most-significant-byte-first transfer buffer. */
void bmx_st77916_pack_rgb565(uint8_t *restrict dst, const uint8_t *restrict src,
        int stride, int row_bytes, int rows) {
    if (stride == row_bytes) {
        row_bytes *= rows;
        rows = 1;
    }
    for (int row = 0; row < rows; ++row) {
        const uint8_t *p = src + (size_t)row * stride;
        int left = row_bytes;
#if defined(__GNUC__)
        if ((((uintptr_t)p | (uintptr_t)dst) & 3u) == 0) {
            while (left >= 4) {
                uint32_t pair = *(const wire_word *)p;
                pair = ((pair & UINT32_C(0x00ff00ff)) << 8) |
                       ((pair >> 8) & UINT32_C(0x00ff00ff));
                *(wire_word *)dst = pair;
                p += 4;
                dst += 4;
                left -= 4;
            }
        }
#endif
        while (left > 0) {
            *dst++ = p[1];
            *dst++ = p[0];
            p += 2;
            left -= 2;
        }
    }
}
