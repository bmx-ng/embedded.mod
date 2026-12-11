/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <assert.h>
#include <stdint.h>

#include "../graphics2d.mod/native/graphics2d_math.c"

static void check_footprint(int width, int height, int pivot_x, int pivot_y) {
    for (int angle = -1800; angle < 1800; ++angle) {
        int left, top, right, bottom, c, s;
        int visible = bmx_graphics2d_rotated_bounds(-4, 7, width, height,
            pivot_x, pivot_y, angle, -110, -100, 100, 110,
            &left, &top, &right, &bottom, &c, &s);
        /* Independently sample every destination centre, even outside the
           computed rectangle. A missed texel leaves trails during motion. */
        for (int y = -100; y < 110; ++y) {
            for (int x = -110; x < 100; ++x) {
                int64_t u = pivot_x * 65536LL + 32768 + (x + 4) * c + (y - 7) * s;
                int64_t v = pivot_y * 65536LL + 32768 - (x + 4) * s + (y - 7) * c;
                if (u >= 0 && u < width * 65536LL && v >= 0 && v < height * 65536LL)
                    assert(visible && x >= left && x < right && y >= top && y < bottom);
            }
        }
    }
}

int main(void) {
    check_footprint(1, 1, 0, 0);
    check_footprint(5, 2, -9, -2);
    check_footprint(9, 89, 4, 78);
}
