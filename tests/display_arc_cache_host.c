/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <assert.h>
#include <stdint.h>
#include <string.h>

#include "../drivers.mod/display.mod/native/embedded_display_raster.c"

static void compare_draw(int format, int cx, int cy, int radius, int start,
        int sweep, int width, int clip_y, uint32_t *cache, int words) {
    enum { W = 65, H = 47 };
    const int stride = format == 1 ? (W + 7) / 8 : W * (format == 3 ? 3 : 2);
    uint8_t expected[W * H * 3], actual[sizeof expected];
    memset(expected, 0x5a, sizeof expected);
    memcpy(actual, expected, sizeof actual);
    bmx_embedded_display_draw_arc_with_cache(expected, stride, W, H, format,
        cx, cy, radius, start, sweep, width, 1, clip_y, W - 3, 9, 0x37bd84, NULL, 0);
    bmx_embedded_display_draw_arc_with_cache(actual, stride, W, H, format,
        cx, cy, radius, start, sweep, width, 1, clip_y, W - 3, 9, 0x37bd84, cache, words);
    assert(memcmp(expected, actual, sizeof actual) == 0);
}

int main(void) {
    /* Eight segments, three rings: 1 + 2 * (4 + 9 * 3) = 63 words. */
    const int budgets[] = {0, 12, 13, 62, 63, 64, 1024};
    for (size_t i = 0; i < sizeof budgets / sizeof budgets[0]; ++i) {
        uint32_t storage[1026];
        const int words = budgets[i];
        memset(storage, 0, sizeof storage);
        storage[0] = storage[words + 1] = 0xbaadbeef;
        for (int format = 1; format <= RGB565_BE; ++format) {
            for (int y = 0; y <= 36; y += 3) {
                /* Change clip, translation and storage format on cache hits. */
                compare_draw(format, 26 + y / 6, 23, 20, -30, 40, 3, y, storage + 1, words);
                compare_draw(format, 31, 22, 20, -30, -40, 3, y, storage + 1, words);
            }
            /* Replace keys and exercise the too-large and radius-limit fallbacks. */
            compare_draw(format, 25, 23, 16, 55, 270, 8, 15, storage + 1, words);
            compare_draw(format, -32750, 21, 32768, 0, 1, 1, 19, storage + 1, words);
        }
        /* A slot becomes valid only when the shape fits. */
        if (words >= 63) {
            assert(storage[2] != 0 || storage[2 + (words - 1) / 2] != 0);
        } else {
            for (int j = 0; j < words; ++j) assert(storage[j + 1] == 0);
        }
        assert(storage[0] == 0xbaadbeef && storage[words + 1] == 0xbaadbeef);
    }
    return 0;
}
