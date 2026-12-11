/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include "../../../esp32.mod/drivers.mod/displays.mod/rgb.mod/native/esp32_rgb_preserve.h"

int32_t korvo_slider_separate(const int32_t *w, const int32_t *h,
        int32_t n, int32_t width, int32_t height) {
    return rgb_prefer_separate(w, h, n, width, height);
}

void korvo_slider_copy(uint8_t *dst, const uint8_t *src, int32_t stride,
        const int32_t *x, const int32_t *y, const int32_t *w, const int32_t *h,
        int32_t n, int32_t left, int32_t top, int32_t right, int32_t bottom,
        int32_t separate) {
    rgb_copy_damage(dst, src, stride, x, y, w, h, n, left, top, right, bottom, separate);
}
