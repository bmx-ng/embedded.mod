/* Copyright (c) 2026 Bruce A Henderson and contributors
 * SPDX-License-Identifier: Zlib
 */

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <math.h>

typedef int32_t (*bmx_embedded_display_fill_rgb565_accelerator_t)(
    uint8_t *pixels, int32_t stride, int32_t buffer_width,
    int32_t buffer_height, int32_t x, int32_t y, int32_t width,
    int32_t height, uint32_t color);

static bmx_embedded_display_fill_rgb565_accelerator_t
    bmx_embedded_display_fill_rgb565_accelerator;

void bmx_embedded_display_set_fill_rgb565_accelerator(
        bmx_embedded_display_fill_rgb565_accelerator_t accelerator) {
    bmx_embedded_display_fill_rgb565_accelerator = accelerator;
}

static void bmx_embedded_display_apply_mono1_mask(
        uint8_t *pixel, uint8_t mask, int set) {
    if (set) {
        *pixel |= mask;
    } else {
        *pixel &= (uint8_t)~mask;
    }
}

static void bmx_embedded_display_fill_mono1_bytes(
        uint8_t *pixels, size_t count, uint8_t value) {
    /* Keep packed writes direct: some embedded libc memset paths impose a
       severe penalty on small or managed-PSRAM spans. */
    volatile uint8_t *destination = pixels;
    for (size_t index = 0; index < count; ++index) destination[index] = value;
}

void bmx_embedded_display_fill_mono1(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t x, int32_t y,
        int32_t width, int32_t height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            x < 0 || y < 0 || width <= 0 || height <= 0 ||
            x > buffer_width - width || y > buffer_height - height) return;

    const int32_t first_byte = x >> 3;
    const int32_t last_x = x + width - 1;
    const int32_t last_byte = last_x >> 3;
    const uint8_t first_mask = (uint8_t)(0xffU >> (x & 7));
    const uint8_t last_mask = (uint8_t)(0xffU << (7 - (last_x & 7)));
    const int set = color != 0;
    uint8_t *row = pixels + (size_t)y * (size_t)stride;

    if (((x | width) & 7) == 0) {
        const size_t byte_width = (size_t)width >> 3;
        row += first_byte;
        if (first_byte == 0 && byte_width == (size_t)stride) {
            bmx_embedded_display_fill_mono1_bytes(row,
                byte_width * (size_t)height, set ? 0xff : 0);
            return;
        }
        for (int32_t line = 0; line < height; ++line) {
            bmx_embedded_display_fill_mono1_bytes(row, byte_width,
                set ? 0xff : 0);
            row += stride;
        }
        return;
    }

    for (int32_t line = 0; line < height; ++line) {
        if (first_byte == last_byte) {
            bmx_embedded_display_apply_mono1_mask(row + first_byte,
                (uint8_t)(first_mask & last_mask), set);
        } else {
            bmx_embedded_display_apply_mono1_mask(row + first_byte,
                first_mask, set);
            if (last_byte > first_byte + 1) {
                bmx_embedded_display_fill_mono1_bytes(row + first_byte + 1,
                    (size_t)(last_byte - first_byte - 1), set ? 0xff : 0);
            }
            bmx_embedded_display_apply_mono1_mask(row + last_byte,
                last_mask, set);
        }
        row += stride;
    }
}

static void bmx_embedded_display_fill_rgb565_pixels(
        uint8_t *bytes, size_t count, uint16_t color) {
    if (!count) return;
    if (color == 0 || color == UINT16_MAX) {
        memset(bytes, color ? 0xff : 0, count * sizeof(color));
        return;
    }

    if ((uintptr_t)bytes & 1U) {
        for (size_t i = 0; i < count; ++i) {
            *bytes++ = (uint8_t)color;
            *bytes++ = (uint8_t)(color >> 8);
        }
        return;
    }
    uint16_t *pixels = (uint16_t *)bytes;
    if (((uintptr_t)pixels & 2U) != 0U) {
        *pixels++ = color;
        --count;
    }
    const uint32_t pair = (uint32_t)color | ((uint32_t)color << 16);
    uint32_t *wide = (uint32_t *)pixels;
    const size_t pairs = count / 2;
    for (size_t index = 0; index < pairs; ++index) wide[index] = pair;
    if ((count & 1U) != 0U) ((uint16_t *)(wide + pairs))[0] = color;
}

enum { RGB565_LE = 2, RGB565_BE = 4 };

static inline int is_rgb565(int32_t format) {
    return format == RGB565_LE || format == RGB565_BE;
}

static inline uint16_t packed_rgb565(uint32_t color, int32_t format) {
    uint16_t value = (uint16_t)((((color >> 19) & 0x1fU) << 11) |
        (((color >> 10) & 0x3fU) << 5) | ((color >> 3) & 0x1fU));
    return format == RGB565_BE ? (uint16_t)((value >> 8) | (value << 8)) : value;
}

void bmx_embedded_display_fill_ordered_rgb565(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format, int32_t x, int32_t y,
        int32_t width, int32_t height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            x < 0 || y < 0 || width <= 0 || height <= 0) return;
    if (format == RGB565_LE && bmx_embedded_display_fill_rgb565_accelerator &&
            bmx_embedded_display_fill_rgb565_accelerator(pixels, stride,
                buffer_width, buffer_height, x, y, width, height, color)) return;
    const uint16_t rgb565 = packed_rgb565(color, format);
    uint8_t *row = pixels + (size_t)y * (size_t)stride + (size_t)x * 2U;
    if (x == 0 && (size_t)width * 2U == (size_t)stride) {
        bmx_embedded_display_fill_rgb565_pixels(row,
            (size_t)width * (size_t)height, rgb565);
        return;
    }
    for (int32_t line = 0; line < height; ++line) {
        bmx_embedded_display_fill_rgb565_pixels(row, (size_t)width, rgb565);
        row += stride;
    }
}

void bmx_embedded_display_draw_rect(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t x, int32_t y, int32_t width, int32_t height,
        uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || width <= 0 || height <= 0) return;

    const int32_t right = x + width - 1;
    const int32_t bottom = y + height - 1;
    int32_t span_x = x;
    int32_t span_right = right;
    if (span_x < 0) span_x = 0;
    if (span_right >= buffer_width) span_right = buffer_width - 1;
    if (span_x <= span_right) {
        if ((uint32_t)y < (uint32_t)buffer_height) {
            if (format == 1) {
                bmx_embedded_display_fill_mono1(pixels, stride, buffer_width,
                    buffer_height, span_x, y, span_right - span_x + 1, 1, color);
            } else if (is_rgb565(format)) {
                bmx_embedded_display_fill_ordered_rgb565(pixels, stride, buffer_width,
                    buffer_height, format, span_x, y, span_right - span_x + 1, 1, color);
            } else {
                const uint8_t red = (uint8_t)(color >> 16);
                const uint8_t green = (uint8_t)(color >> 8);
                const uint8_t blue = (uint8_t)color;
                uint8_t *output = pixels + (size_t)y * (size_t)stride +
                    (size_t)span_x * 3U;
                for (int32_t column = span_x; column <= span_right; ++column) {
                    *output++ = red;
                    *output++ = green;
                    *output++ = blue;
                }
            }
        }
        if (bottom != y && (uint32_t)bottom < (uint32_t)buffer_height) {
            if (format == 1) {
                bmx_embedded_display_fill_mono1(pixels, stride, buffer_width,
                    buffer_height, span_x, bottom, span_right - span_x + 1, 1, color);
            } else if (is_rgb565(format)) {
                bmx_embedded_display_fill_ordered_rgb565(pixels, stride, buffer_width,
                    buffer_height, format, span_x, bottom, span_right - span_x + 1, 1, color);
            } else {
                const uint8_t red = (uint8_t)(color >> 16);
                const uint8_t green = (uint8_t)(color >> 8);
                const uint8_t blue = (uint8_t)color;
                uint8_t *output = pixels + (size_t)bottom * (size_t)stride +
                    (size_t)span_x * 3U;
                for (int32_t column = span_x; column <= span_right; ++column) {
                    *output++ = red;
                    *output++ = green;
                    *output++ = blue;
                }
            }
        }
    }

    int32_t span_y = y;
    int32_t span_bottom = bottom;
    if (span_y < 0) span_y = 0;
    if (span_bottom >= buffer_height) span_bottom = buffer_height - 1;
    if (span_y > span_bottom) return;
    const uint16_t rgb565 = packed_rgb565(color, format);
    const uint8_t mono_mask_left = (uint8_t)(0x80U >> (x & 7));
    const uint8_t mono_mask_right = (uint8_t)(0x80U >> (right & 7));
    for (int32_t row = span_y; row <= span_bottom; ++row) {
        uint8_t *output = pixels + (size_t)row * (size_t)stride;
        if ((uint32_t)x < (uint32_t)buffer_width) {
            if (format == 1) {
                if (color) output[x >> 3] |= mono_mask_left;
                else output[x >> 3] &= (uint8_t)~mono_mask_left;
            } else if (is_rgb565(format)) {
                output += (size_t)x * 2U;
                output[0] = (uint8_t)rgb565;
                output[1] = (uint8_t)(rgb565 >> 8);
            } else {
                output += (size_t)x * 3U;
                output[0] = (uint8_t)(color >> 16);
                output[1] = (uint8_t)(color >> 8);
                output[2] = (uint8_t)color;
            }
        }
        if (right != x && (uint32_t)right < (uint32_t)buffer_width) {
            output = pixels + (size_t)row * (size_t)stride;
            if (format == 1) {
                if (color) output[right >> 3] |= mono_mask_right;
                else output[right >> 3] &= (uint8_t)~mono_mask_right;
            } else if (is_rgb565(format)) {
                output += (size_t)right * 2U;
                output[0] = (uint8_t)rgb565;
                output[1] = (uint8_t)(rgb565 >> 8);
            } else {
                output += (size_t)right * 3U;
                output[0] = (uint8_t)(color >> 16);
                output[1] = (uint8_t)(color >> 8);
                output[2] = (uint8_t)color;
            }
        }
    }
}

void bmx_embedded_display_draw_line(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t x0, int32_t y0, int32_t x1, int32_t y1, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE) return;

    const uint16_t rgb565 = packed_rgb565(color, format);
    const int32_t dx = x1 >= x0 ? x1 - x0 : x0 - x1;
    const int32_t dy_abs = y1 >= y0 ? y1 - y0 : y0 - y1;
    const int32_t dy = -dy_abs;
    const int32_t sx = x0 < x1 ? 1 : -1;
    const int32_t sy = y0 < y1 ? 1 : -1;
    int32_t error = dx + dy;

    for (;;) {
        if ((uint32_t)x0 < (uint32_t)buffer_width &&
                (uint32_t)y0 < (uint32_t)buffer_height) {
            uint8_t *row = pixels + (size_t)y0 * (size_t)stride;
            if (format == 1) {
                uint8_t *pixel = row + (x0 >> 3);
                const uint8_t mask = (uint8_t)(0x80U >> (x0 & 7));
                if (color) *pixel |= mask;
                else *pixel &= (uint8_t)~mask;
            } else if (is_rgb565(format)) {
                uint8_t *pixel = row + (size_t)x0 * 2U;
                pixel[0] = (uint8_t)rgb565;
                pixel[1] = (uint8_t)(rgb565 >> 8);
            } else {
                uint8_t *pixel = row + (size_t)x0 * 3U;
                pixel[0] = (uint8_t)(color >> 16);
                pixel[1] = (uint8_t)(color >> 8);
                pixel[2] = (uint8_t)color;
            }
        }
        if (x0 == x1 && y0 == y1) break;
        const int32_t twice_error = error * 2;
        if (twice_error >= dy) {
            error += dy;
            x0 += sx;
        }
        if (twice_error <= dx) {
            error += dx;
            y0 += sy;
        }
    }
}

static void bmx_embedded_display_write_pixel(uint8_t *pixels, int32_t stride,
        int32_t format, int32_t x, int32_t y, uint32_t color,
        uint16_t rgb565) {
    uint8_t *row = pixels + (size_t)y * (size_t)stride;
    if (format == 1) {
        uint8_t *pixel = row + (x >> 3);
        const uint8_t mask = (uint8_t)(0x80U >> (x & 7));
        if (color) *pixel |= mask;
        else *pixel &= (uint8_t)~mask;
    } else if (is_rgb565(format)) {
        uint8_t *pixel = row + (size_t)x * 2U;
        pixel[0] = (uint8_t)rgb565;
        pixel[1] = (uint8_t)(rgb565 >> 8);
    } else {
        uint8_t *pixel = row + (size_t)x * 3U;
        pixel[0] = (uint8_t)(color >> 16);
        pixel[1] = (uint8_t)(color >> 8);
        pixel[2] = (uint8_t)color;
    }
}

static void bmx_embedded_display_write_clipped_pixel(uint8_t *pixels,
        int32_t stride, int32_t format, int32_t x, int32_t y,
        int32_t clip_x, int32_t clip_y, int32_t clip_x1, int32_t clip_y1,
        uint32_t color, uint16_t rgb565) {
    if (x < clip_x || x >= clip_x1 || y < clip_y || y >= clip_y1) return;
    bmx_embedded_display_write_pixel(pixels, stride, format, x, y, color,
        rgb565);
}

static void bmx_embedded_display_draw_clipped_line(uint8_t *pixels,
        int32_t stride, int32_t format, int32_t x0, int32_t y0,
        int32_t x1, int32_t y1, int32_t clip_x, int32_t clip_y,
        int32_t clip_x1, int32_t clip_y1, uint32_t color, uint16_t rgb565) {
    const int32_t dx = x1 >= x0 ? x1 - x0 : x0 - x1;
    const int32_t dy_abs = y1 >= y0 ? y1 - y0 : y0 - y1;
    const int32_t dy = -dy_abs;
    const int32_t sx = x0 < x1 ? 1 : -1;
    const int32_t sy = y0 < y1 ? 1 : -1;
    int32_t error = dx + dy;
    if (is_rgb565(format) && (((uintptr_t)pixels | (uintptr_t)stride) & 1U) == 0) {
        for (;;) {
            if (x0 >= clip_x && x0 < clip_x1 &&
                    y0 >= clip_y && y0 < clip_y1) {
                uint16_t *pixel = (uint16_t *)(pixels +
                    (size_t)y0 * (size_t)stride + (size_t)x0 * 2U);
                *pixel = rgb565;
            }
            if (x0 == x1 && y0 == y1) break;
            const int32_t twice_error = error * 2;
            if (twice_error >= dy) {
                error += dy;
                x0 += sx;
            }
            if (twice_error <= dx) {
                error += dx;
                y0 += sy;
            }
        }
        return;
    }
    for (;;) {
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            x0, y0, clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
        if (x0 == x1 && y0 == y1) break;
        const int32_t twice_error = error * 2;
        if (twice_error >= dy) {
            error += dy;
            x0 += sx;
        }
        if (twice_error <= dx) {
            error += dx;
            y0 += sy;
        }
    }
}

void bmx_embedded_display_draw_polyline(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        const int32_t *x, const int32_t *y, int32_t count,
        int32_t offset_x, int32_t offset_y, int32_t clip_x, int32_t clip_y,
        int32_t clip_width, int32_t clip_height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || !x || !y || count < 2 || clip_x < 0 ||
            clip_y < 0 || clip_width <= 0 || clip_height <= 0 ||
            clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;
    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const uint16_t rgb565 = packed_rgb565(color, format);
    for (int32_t index = 1; index < count; ++index) {
        bmx_embedded_display_draw_clipped_line(pixels, stride, format,
            x[index - 1] + offset_x, y[index - 1] + offset_y,
            x[index] + offset_x, y[index] + offset_y,
            clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
    }
}

void bmx_embedded_display_draw_circle(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t center_x, int32_t center_y, int32_t radius,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || radius < 0 || clip_x < 0 ||
            clip_y < 0 || clip_width <= 0 || clip_height <= 0 ||
            clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;

    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const uint16_t rgb565 = packed_rgb565(color, format);
    int32_t x = radius;
    int32_t y = 0;
    int32_t error = 1 - radius;
    while (x >= y) {
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x + x, center_y + y, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x + y, center_y + x, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x - y, center_y + x, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x - x, center_y + y, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x - x, center_y - y, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x - y, center_y - x, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x + y, center_y - x, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            center_x + x, center_y - y, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        ++y;
        if (error < 0) {
            error += 2 * y + 1;
        } else {
            --x;
            error += 2 * (y - x + 1);
        }
    }
}

static void bmx_embedded_display_fill_clipped_span(uint8_t *pixels,
        int32_t stride, int32_t buffer_width, int32_t buffer_height,
        int32_t format, int32_t x0, int32_t x1, int32_t y,
        int32_t clip_x, int32_t clip_y, int32_t clip_x1, int32_t clip_y1,
        uint32_t color) {
    if (y < clip_y || y >= clip_y1) return;
    if (x0 < clip_x) x0 = clip_x;
    if (x1 >= clip_x1) x1 = clip_x1 - 1;
    if (x0 > x1) return;
    const int32_t width = x1 - x0 + 1;
    if (format == 1) {
        bmx_embedded_display_fill_mono1(pixels, stride, buffer_width,
            buffer_height, x0, y, width, 1, color);
    } else if (is_rgb565(format)) {
        bmx_embedded_display_fill_ordered_rgb565(pixels, stride, buffer_width,
            buffer_height, format, x0, y, width, 1, color);
    } else {
        const uint16_t unused_rgb565 = 0;
        for (int32_t x = x0; x <= x1; ++x) {
            bmx_embedded_display_write_pixel(pixels, stride, format, x, y,
                color, unused_rgb565);
        }
    }
}

void bmx_embedded_display_fill_circle(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t center_x, int32_t center_y, int32_t radius,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || radius < 0 || clip_x < 0 ||
            clip_y < 0 || clip_width <= 0 || clip_height <= 0 ||
            clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;

    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const int64_t radius_squared = (int64_t)radius * radius;
    int32_t extent = 0;
    for (int32_t offset = radius; offset >= 0; --offset) {
        while (extent < radius &&
                (int64_t)(extent + 1) * (extent + 1) +
                (int64_t)offset * offset <= radius_squared) ++extent;
        bmx_embedded_display_fill_clipped_span(pixels, stride, buffer_width,
            buffer_height, format, center_x - extent, center_x + extent,
            center_y - offset, clip_x, clip_y, clip_x1, clip_y1, color);
        if (offset) {
            bmx_embedded_display_fill_clipped_span(pixels, stride, buffer_width,
                buffer_height, format, center_x - extent, center_x + extent,
                center_y + offset, clip_x, clip_y, clip_x1, clip_y1, color);
        }
    }
}

void bmx_embedded_display_draw_round_rect(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t x, int32_t y, int32_t width, int32_t height, int32_t radius,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || width <= 0 || height <= 0 ||
            radius < 0 || clip_x < 0 || clip_y < 0 || clip_width <= 0 ||
            clip_height <= 0 || clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;

    int32_t maximum_radius = width / 2;
    if (height / 2 < maximum_radius) maximum_radius = height / 2;
    if (radius > maximum_radius) radius = maximum_radius;
    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const uint16_t rgb565 = packed_rgb565(color, format);
    if (radius == 0) {
        bmx_embedded_display_draw_clipped_line(pixels, stride, format,
            x, y, x + width - 1, y, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_draw_clipped_line(pixels, stride, format,
            x, y + height - 1, x + width - 1, y + height - 1,
            clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_draw_clipped_line(pixels, stride, format,
            x, y, x, y + height - 1, clip_x, clip_y, clip_x1, clip_y1,
            color, rgb565);
        bmx_embedded_display_draw_clipped_line(pixels, stride, format,
            x + width - 1, y, x + width - 1, y + height - 1,
            clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
        return;
    }

    const int32_t left_center = x + radius;
    const int32_t right_center = x + width - radius - 1;
    const int32_t top_center = y + radius;
    const int32_t bottom_center = y + height - radius - 1;
    bmx_embedded_display_draw_clipped_line(pixels, stride, format,
        left_center, y, right_center, y, clip_x, clip_y, clip_x1, clip_y1,
        color, rgb565);
    bmx_embedded_display_draw_clipped_line(pixels, stride, format,
        left_center, y + height - 1, right_center, y + height - 1,
        clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
    bmx_embedded_display_draw_clipped_line(pixels, stride, format,
        x, top_center, x, bottom_center, clip_x, clip_y, clip_x1, clip_y1,
        color, rgb565);
    bmx_embedded_display_draw_clipped_line(pixels, stride, format,
        x + width - 1, top_center, x + width - 1, bottom_center,
        clip_x, clip_y, clip_x1, clip_y1, color, rgb565);

    int32_t curve_x = radius;
    int32_t curve_y = 0;
    int32_t error = 1 - radius;
    while (curve_x >= curve_y) {
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            left_center - curve_x, top_center - curve_y, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            left_center - curve_y, top_center - curve_x, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            right_center + curve_x, top_center - curve_y, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            right_center + curve_y, top_center - curve_x, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            left_center - curve_x, bottom_center + curve_y, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            left_center - curve_y, bottom_center + curve_x, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            right_center + curve_x, bottom_center + curve_y, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        bmx_embedded_display_write_clipped_pixel(pixels, stride, format,
            right_center + curve_y, bottom_center + curve_x, clip_x, clip_y,
            clip_x1, clip_y1, color, rgb565);
        ++curve_y;
        if (error < 0) {
            error += 2 * curve_y + 1;
        } else {
            --curve_x;
            error += 2 * (curve_y - curve_x + 1);
        }
    }
}

void bmx_embedded_display_fill_round_rect(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t x, int32_t y, int32_t width, int32_t height, int32_t radius,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || width <= 0 || height <= 0 ||
            radius < 0 || clip_x < 0 || clip_y < 0 || clip_width <= 0 ||
            clip_height <= 0 || clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;

    int32_t maximum_radius = width / 2;
    if (height / 2 < maximum_radius) maximum_radius = height / 2;
    if (radius > maximum_radius) radius = maximum_radius;
    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const int32_t left_center = x + radius;
    const int32_t right_center = x + width - radius - 1;
    const int32_t top_center = y + radius;
    const int32_t bottom_center = y + height - radius - 1;
    int32_t extent = 0;
    const int64_t radius_squared = (int64_t)radius * radius;
    for (int32_t offset = radius; offset >= 0; --offset) {
        while (extent < radius &&
                (int64_t)(extent + 1) * (extent + 1) +
                (int64_t)offset * offset <= radius_squared) ++extent;
        bmx_embedded_display_fill_clipped_span(pixels, stride, buffer_width,
            buffer_height, format, left_center - extent,
            right_center + extent, top_center - offset, clip_x, clip_y,
            clip_x1, clip_y1, color);
        if (offset) {
            bmx_embedded_display_fill_clipped_span(pixels, stride,
                buffer_width, buffer_height, format, left_center - extent,
                right_center + extent, bottom_center + offset, clip_x, clip_y,
                clip_x1, clip_y1, color);
        }
    }
    int32_t middle_x = x > clip_x ? x : clip_x;
    int32_t middle_x1 = x + width < clip_x1 ? x + width : clip_x1;
    int32_t middle_y = top_center + 1 > clip_y ? top_center + 1 : clip_y;
    int32_t middle_y1 = bottom_center + 1 < clip_y1 ?
        bottom_center + 1 : clip_y1;
    if (middle_x < middle_x1 && middle_y < middle_y1) {
        if (format == 1) {
            bmx_embedded_display_fill_mono1(pixels, stride, buffer_width,
                buffer_height, middle_x, middle_y, middle_x1 - middle_x,
                middle_y1 - middle_y, color);
        } else if (is_rgb565(format)) {
            bmx_embedded_display_fill_ordered_rgb565(pixels, stride, buffer_width,
                buffer_height, format, middle_x, middle_y, middle_x1 - middle_x,
                middle_y1 - middle_y, color);
        } else {
            for (int32_t row = middle_y; row < middle_y1; ++row) {
                bmx_embedded_display_fill_clipped_span(pixels, stride,
                    buffer_width, buffer_height, format, middle_x,
                    middle_x1 - 1, row, clip_x, clip_y, clip_x1, clip_y1,
                    color);
            }
        }
    }
}

static int32_t arc_offset(double direction, int32_t radius) {
    const double value = direction * (double)radius;
    return (int32_t)(value >= 0.0 ? value + 0.5 : value - 0.5);
}

static uint32_t pack_arc_point(int32_t x, int32_t y) {
    return (uint32_t)(uint16_t)x | ((uint32_t)(uint16_t)y << 16);
}

static void draw_arc_vertices(uint8_t *pixels, int32_t stride, int32_t format,
        int32_t center_x, int32_t center_y, const uint32_t *row, int32_t segments,
        int32_t width, int32_t clip_x, int32_t clip_y, int32_t clip_x1,
        int32_t clip_y1, uint32_t color, uint16_t rgb565) {
    for (int32_t segment = 0; segment < segments; ++segment, row += width) {
        for (int32_t ring = 0; ring < width; ++ring) {
            const uint32_t a = row[ring], b = row[width + ring];
            const int32_t x0 = center_x + (int16_t)a, x1 = center_x + (int16_t)b;
            const int32_t y0 = center_y + (int16_t)(a >> 16), y1 = center_y + (int16_t)(b >> 16);
            if ((y0 < clip_y && y1 < clip_y) || (y0 >= clip_y1 && y1 >= clip_y1) ||
                (x0 < clip_x && x1 < clip_x) || (x0 >= clip_x1 && x1 >= clip_x1)) continue;
            bmx_embedded_display_draw_clipped_line(pixels, stride, format, x0, y0, x1, y1,
                clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
        }
    }
}

void bmx_embedded_display_draw_arc_with_cache(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        int32_t center_x, int32_t center_y, int32_t radius,
        int32_t start_degrees, int32_t sweep_degrees, int32_t line_width,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color, uint32_t *cache, int32_t cache_words) {
    if (!pixels || stride <= 0 || buffer_width <= 0 || buffer_height <= 0 ||
            format < 1 || format > RGB565_BE || radius <= 0 || sweep_degrees == 0 ||
            line_width <= 0 || clip_x < 0 || clip_y < 0 || clip_width <= 0 ||
            clip_height <= 0 || clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;
    if (line_width > radius) line_width = radius;

    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const uint16_t rgb565 = packed_rgb565(color, format);
    const uint32_t absolute_sweep = sweep_degrees < 0 ? 0u - (uint32_t)sweep_degrees : (uint32_t)sweep_degrees;
    const int32_t segment_count = absolute_sweep / 5 > 0 ? absolute_sweep / 5 : 1;
    const double degrees_to_radians = 0.01745329251994329576923690768489;

    /* One replacement index, then two equal slots. Each slot contains four
       key words followed by (segments + 1) rows of packed signed x/y pairs.
       Slots belong to the backing raster; no retained pixel or native pointer. */
    uint32_t *vertices = NULL;
    if (cache && cache_words >= 13 && radius <= INT16_MAX) {
        const int32_t slot_words = (cache_words - 1) / 2;
        if (line_width <= (slot_words - 4) / (segment_count + 1)) {
            const int recent = (int)(cache[0] & 1u);
            for (int i = 0; i < 2; ++i) {
                const int index = recent ^ i;
                uint32_t *slot = cache + 1 + index * slot_words;
                if (slot[0] == (uint32_t)radius && slot[1] == (uint32_t)start_degrees &&
                        slot[2] == (uint32_t)sweep_degrees && slot[3] == (uint32_t)line_width) {
                    cache[0] = (uint32_t)index;
                    draw_arc_vertices(pixels, stride, format, center_x, center_y, slot + 4,
                        segment_count, line_width, clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
                    return;
                }
            }
            const int index = recent ^ 1;
            uint32_t *slot = cache + 1 + index * slot_words;
            slot[0] = (uint32_t)radius;
            slot[1] = (uint32_t)start_degrees;
            slot[2] = (uint32_t)sweep_degrees;
            slot[3] = (uint32_t)line_width;
            cache[0] = (uint32_t)index;
            vertices = slot + 4;
        }
    }

    double angle = (double)start_degrees * degrees_to_radians;
    double previous_cosine = cos(angle);
    double previous_sine = sin(angle);
    for (int32_t segment = 1; segment <= segment_count; ++segment) {
        angle = ((double)start_degrees + (double)sweep_degrees *
            (double)segment / (double)segment_count) * degrees_to_radians;
        const double cosine = cos(angle);
        const double sine = sin(angle);
        for (int32_t ring = 0; ring < line_width; ++ring) {
            const int32_t ring_radius = radius - ring;
            const int32_t x = arc_offset(cosine, ring_radius);
            const int32_t y = arc_offset(sine, ring_radius);
            if (vertices) {
                if (segment == 1) vertices[ring] = pack_arc_point(
                    arc_offset(previous_cosine, ring_radius), arc_offset(previous_sine, ring_radius));
                vertices[segment * line_width + ring] = pack_arc_point(x, y);
            } else {
                bmx_embedded_display_draw_clipped_line(pixels, stride, format,
                    center_x + arc_offset(previous_cosine, ring_radius),
                    center_y + arc_offset(previous_sine, ring_radius),
                    center_x + x, center_y + y, clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
            }
        }
        previous_cosine = cosine;
        previous_sine = sine;
    }
    if (vertices) draw_arc_vertices(pixels, stride, format, center_x, center_y, vertices,
        segment_count, line_width, clip_x, clip_y, clip_x1, clip_y1, color, rgb565);
}

void bmx_embedded_display_draw_mono1_mask(uint8_t *pixels, int32_t stride,
        int32_t buffer_width, int32_t buffer_height, int32_t format,
        const uint8_t *mask, int32_t mask_stride, int32_t mask_width,
        int32_t mask_height, int32_t x, int32_t y, int32_t scale,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t color) {
    if (!pixels || !mask || stride <= 0 || buffer_width <= 0 ||
            buffer_height <= 0 || format < 1 || format > RGB565_BE ||
            mask_width <= 0 || mask_height <= 0 ||
            mask_stride < (mask_width + 7) / 8 || scale <= 0 ||
            clip_x < 0 || clip_y < 0 || clip_width <= 0 || clip_height <= 0 ||
            clip_x + clip_width > buffer_width ||
            clip_y + clip_height > buffer_height) return;

    const int32_t clip_x1 = clip_x + clip_width;
    const int32_t clip_y1 = clip_y + clip_height;
    const uint16_t rgb565 = packed_rgb565(color, format);

    /* Small bitmap fonts overwhelmingly use an unscaled RGB565 mask. Keep
       that hot path free of run detection, generic scale loops, and per-pixel
       format tests. */
    if (is_rgb565(format) && scale == 1) {
        int32_t first_column = clip_x - x;
        int32_t last_column = clip_x1 - x;
        if (first_column < 0) first_column = 0;
        if (last_column > mask_width) last_column = mask_width;
        if (first_column >= last_column) return;

        for (int32_t row = 0; row < mask_height; ++row) {
            const int32_t output_y = y + row;
            if (output_y < clip_y || output_y >= clip_y1) continue;
            const uint8_t *mask_row = mask + (size_t)row * (size_t)mask_stride;
            uint8_t *output = pixels + (size_t)output_y * (size_t)stride +
                (size_t)(x + first_column) * 2U;
            for (int32_t column = first_column; column < last_column; ++column) {
                if (mask_row[column >> 3] &
                        (uint8_t)(0x80U >> (column & 7))) {
                    output[0] = (uint8_t)rgb565;
                    output[1] = (uint8_t)(rgb565 >> 8);
                }
                output += 2;
            }
        }
        return;
    }

    /* Convert scaled RGB565 mask rows into horizontal runs so enlarged glyphs
       use wide fills instead of the generic per-destination-pixel path. */
    if (is_rgb565(format)) {
        for (int32_t row = 0; row < mask_height; ++row) {
            const int32_t output_y = y + row * scale;
            if (output_y >= clip_y1 || output_y + scale <= clip_y) continue;
            const uint8_t *mask_row = mask + (size_t)row * (size_t)mask_stride;
            int32_t first_y = output_y < clip_y ? clip_y : output_y;
            int32_t last_y = output_y + scale;
            if (last_y > clip_y1) last_y = clip_y1;
            int32_t column = 0;
            while (column < mask_width) {
                while (column < mask_width && !(mask_row[column >> 3] &
                        (uint8_t)(0x80U >> (column & 7)))) ++column;
                const int32_t run_start = column;
                while (column < mask_width && (mask_row[column >> 3] &
                        (uint8_t)(0x80U >> (column & 7)))) ++column;
                if (run_start == column) break;
                int32_t first_x = x + run_start * scale;
                int32_t last_x = x + column * scale;
                if (first_x < clip_x) first_x = clip_x;
                if (last_x > clip_x1) last_x = clip_x1;
                if (first_x >= last_x) continue;
                for (int32_t py = first_y; py < last_y; ++py) {
                    uint8_t *output = pixels + (size_t)py * (size_t)stride +
                        (size_t)first_x * 2U;
                    bmx_embedded_display_fill_rgb565_pixels(output,
                        (size_t)(last_x - first_x), rgb565);
                }
            }
        }
        return;
    }

    for (int32_t row = 0; row < mask_height; ++row) {
        const int32_t output_y = y + row * scale;
        if (output_y >= clip_y1 || output_y + scale <= clip_y) continue;
        const uint8_t *mask_row = mask + (size_t)row * (size_t)mask_stride;
        for (int32_t column = 0; column < mask_width; ++column) {
            if (!(mask_row[column >> 3] & (uint8_t)(0x80U >> (column & 7)))) continue;
            const int32_t output_x = x + column * scale;
            if (output_x >= clip_x1 || output_x + scale <= clip_x) continue;
            int32_t first_y = output_y < clip_y ? clip_y : output_y;
            int32_t last_y = output_y + scale;
            if (last_y > clip_y1) last_y = clip_y1;
            int32_t first_x = output_x < clip_x ? clip_x : output_x;
            int32_t last_x = output_x + scale;
            if (last_x > clip_x1) last_x = clip_x1;
            for (int32_t py = first_y; py < last_y; ++py) {
                for (int32_t px = first_x; px < last_x; ++px) {
                    bmx_embedded_display_write_pixel(pixels, stride, format,
                        px, py, color, rgb565);
                }
            }
        }
    }
}

/* A slice perpendicular to the colour axis. Coordinates are relative to the
   original shape, even when only part of a slice is in the raster window. */
static void gradient_extent(int width, int height, int radius, int horizontal,
        int index, int *begin, int *end) {
    int length = horizontal ? width : height;
    int breadth = horizontal ? height : width;
    int distance = index < radius ? radius - index : 0;
    int far = index - (length - radius - 1);
    /* The solid scan converter includes the whole top-centre row even
       when a diameter occupies the entire (even) height. */
    if ((horizontal || index > radius) && far > distance) distance = far;
    int inset = 0;
    if (distance > 0) {
        int64_t square = (int64_t)radius * radius - (int64_t)distance * distance;
        int low = 0, high = radius;
        while (low < high) {
            int mid = low + (high - low + 1) / 2;
            if ((int64_t)mid * mid <= square) low = mid;
            else high = mid - 1;
        }
        inset = radius - low;
    }
    *begin = inset;
    *end = breadth - inset;
    if (horizontal && *end <= radius) *end = radius + 1;
}

static uint32_t gradient_color(int length, int index, uint32_t first, uint32_t last) {
    if (length == 1) return first;
    uint32_t color = 0;
    unsigned span = (unsigned)length - 1;
    for (unsigned shift = 0; shift <= 16; shift += 8) {
        unsigned a = (first >> shift) & 255, b = (last >> shift) & 255;
        unsigned channel;
        if (span <= 0xffffff)
            channel = (a * (span - index) + b * index + span / 2) / span;
        else
            channel = ((uint64_t)a * (span - index) + (uint64_t)b * index + span / 2) / span;
        color |= channel << shift;
    }
    return color;
}

uint32_t bmx_gradient_slice(int width, int height, int radius, int horizontal,
        int index, uint32_t first, uint32_t last, int *begin, int *end) {
    gradient_extent(width, height, radius, horizontal, index, begin, end);
    return gradient_color(horizontal ? width : height, index, first, last);
}

void bmx_gradient_fill(uint8_t *pixels, int stride, int format, int x, int y,
        int width, int height, int radius, int horizontal, uint32_t first,
        uint32_t last, int left, int top, int right, int bottom) {
    /* The visible row nearest the centre contains every other visible row's
       span. Use its final pixels as the horizontal ramp, even on a short tile. */
    int64_t centre = (int64_t)y + height / 2;
    int pattern = centre < top ? top : centre >= bottom ? bottom - 1 : (int)centre;
    int bytes = is_rgb565(format) ? 2 : 3;
    int copy_ramp = horizontal && format != 1;
    for (int step = 0; step < bottom - top; ++step) {
        int row = top + step;
        if (copy_ramp) {
            if (step == 0) row = pattern;
            else if (row <= pattern) --row;
        }
        int lo, hi;
        gradient_extent(width, height, radius, 0, row - y, &lo, &hi);
        if (lo < left - x) lo = left - x;
        if (hi > right - x) hi = right - x;
        if (lo >= hi) continue;
        lo += x;
        hi += x;
        uint8_t *dst = pixels + (size_t)row * stride;
        if (copy_ramp && row != pattern) {
            size_t offset = (size_t)lo * bytes;
            memcpy(dst + offset, pixels + (size_t)pattern * stride + offset, (size_t)(hi - lo) * bytes);
        } else if (horizontal) {
            for (int col = lo; col < hi; ++col) {
                uint32_t color = gradient_color(width, col - x, first, last);
                bmx_embedded_display_write_pixel(pixels, stride, format, col, row, color, packed_rgb565(color, format));
            }
        } else {
            uint32_t color = gradient_color(height, row - y, first, last);
            uint16_t packed = packed_rgb565(color, format);
            if (is_rgb565(format))
                bmx_embedded_display_fill_rgb565_pixels(dst + (size_t)lo * 2, hi - lo, packed);
            else
                for (int col = lo; col < hi; ++col)
                    bmx_embedded_display_write_pixel(pixels, stride, format, col, row, color, packed);
        }
    }
}
