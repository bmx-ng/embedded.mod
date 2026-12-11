/* Copyright (c) 2026 Bruce A Henderson and contributors
 * SPDX-License-Identifier: Zlib
 */

#include <math.h>

#define BMX_GRAPHICS2D_DEGREES_TO_RADIANS 0.01745329251994329576923690768489

double bmx_graphics2d_sin(double degrees) {
    return sin(degrees * BMX_GRAPHICS2D_DEGREES_TO_RADIANS);
}

double bmx_graphics2d_cos(double degrees) {
    return cos(degrees * BMX_GRAPHICS2D_DEGREES_TO_RADIANS);
}

void bmx_graphics2d_rotation_axes(int angle10, int *c, int *s) {
    const double angle = (angle10 % 3600) / 10.0;
    *c = (int)round(bmx_graphics2d_cos(angle) * 65536.0);
    *s = (int)round(bmx_graphics2d_sin(angle) * 65536.0);
}

/* Invert the actual quantized 16.16 sampler. Its texels extend half a
   pixel beyond their centres. Including ties on either edge is conservative. */
int bmx_graphics2d_rotated_bounds(int x, int y, int width, int height,
        int pivot_x, int pivot_y, int angle10, int clip_left, int clip_top,
        int clip_right, int clip_bottom, int *left, int *top, int *right,
        int *bottom, int *c, int *s) {
    if (width <= 0 || height <= 0) return 0;
    bmx_graphics2d_rotation_axes(angle10, c, s);
    const double cosine = *c, sine = *s;
    const double norm = (cosine * cosine + sine * sine) / 65536.0;
    const double mx = (width - 1) * 0.5 - pivot_x;
    const double my = (height - 1) * 0.5 - pivot_y;
    const double cx = x + (cosine * mx - sine * my) / norm;
    const double cy = y + (sine * mx + cosine * my) / norm;
    const double rx = (fabs(cosine) * width + fabs(sine) * height) / (2 * norm);
    const double ry = (fabs(sine) * width + fabs(cosine) * height) / (2 * norm);
    /* At large signed coordinates the centre and extent can cancel. Allow
       a few double-precision ulps at the largest supported coordinate so an
       exact integer boundary cannot lose its edge pixel during rounding. */
    const double guard = 0.00001;
    const double x0 = fmax(clip_left, ceil(cx - rx - guard));
    const double y0 = fmax(clip_top, ceil(cy - ry - guard));
    const double x1 = fmin(clip_right, floor(cx + rx + guard) + 1);
    const double y1 = fmin(clip_bottom, floor(cy + ry + guard) + 1);
    if (x0 >= x1 || y0 >= y1) return 0;
    *left = (int)x0; *right = (int)x1;
    *top = (int)y0; *bottom = (int)y1;
    return 1;
}
