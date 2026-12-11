/* Copyright (c) 2026 Bruce A Henderson and contributors
 * SPDX-License-Identifier: Zlib
 */

#include <stddef.h>
#include <stdint.h>
#include <string.h>

#define BMX_EMBEDDED_IMAGE_FLIP_X 1
#define BMX_EMBEDDED_IMAGE_FLIP_Y 2
#define BMX_DISPLAY_PIXEL_FORMAT_MONO1 1
#define BMX_DISPLAY_PIXEL_FORMAT_RGB565 2
#define BMX_DISPLAY_PIXEL_FORMAT_RGB888 3

/* Exact floor(value / 255) for the 16-bit numerators produced by channel
   tinting and source-over blending. Callers add 127 before this operation to
   retain the shared round-to-nearest colour contract. */
static inline uint32_t bmx_embedded_display_divide_255(uint32_t value) {
    return (value + 1U + (value >> 8)) >> 8;
}

typedef int32_t (*bmx_embedded_display_blit_rgb565_accelerator_t)(
    uint8_t *target, int32_t target_stride, int32_t target_width,
    int32_t target_height, const uint8_t *source, int32_t source_stride,
    int32_t source_width, int32_t source_height, int32_t source_format,
    int32_t destination_x, int32_t destination_y, int32_t destination_width,
    int32_t destination_height, int32_t clip_x, int32_t clip_y,
    int32_t clip_width, int32_t clip_height, uint32_t tint,
    int32_t opacity, int32_t draw_flags);

static bmx_embedded_display_blit_rgb565_accelerator_t
    bmx_embedded_display_blit_rgb565_accelerator;

void bmx_embedded_display_set_blit_rgb565_accelerator(
        bmx_embedded_display_blit_rgb565_accelerator_t accelerator) {
    bmx_embedded_display_blit_rgb565_accelerator = accelerator;
}

int32_t bmx_embedded_display_blit_mono1(uint8_t *target,
        int32_t target_stride, int32_t target_width, int32_t target_height,
        const uint8_t *source, int32_t source_stride, int32_t source_width,
        int32_t source_height, int32_t source_format, int32_t destination_x,
        int32_t destination_y, int32_t destination_width, int32_t destination_height,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t tint, int32_t opacity,
        int32_t draw_flags) {
    const int32_t source_bytes_per_pixel = source_format ==
        BMX_DISPLAY_PIXEL_FORMAT_RGB565 ? 2 : 3;
    if (!target || !source || target_stride <= 0 || target_width <= 0 ||
            target_height <= 0 || source_stride <= 0 || source_width <= 0 ||
            source_height <= 0 || destination_width <= 0 ||
            destination_height <= 0 || clip_width <= 0 || clip_height <= 0 ||
            (source_format != BMX_DISPLAY_PIXEL_FORMAT_RGB565 &&
                source_format != BMX_DISPLAY_PIXEL_FORMAT_RGB888) ||
            target_stride < (target_width + 7) / 8 ||
            source_stride < source_width * source_bytes_per_pixel ||
            opacity <= 0 || opacity > 255 || clip_x < 0 || clip_y < 0 ||
            clip_x + clip_width > target_width ||
            clip_y + clip_height > target_height || clip_x < destination_x ||
            clip_y < destination_y ||
            clip_x + clip_width > destination_x + destination_width ||
            clip_y + clip_height > destination_y + destination_height) return 0;

    draw_flags &= BMX_EMBEDDED_IMAGE_FLIP_X | BMX_EMBEDDED_IMAGE_FLIP_Y;

    for (int32_t y = clip_y; y < clip_y + clip_height; ++y) {
        int32_t source_y = (int32_t)(((int64_t)(y - destination_y) *
            source_height) / destination_height);
        if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_Y) {
            source_y = source_height - 1 - source_y;
        }
        const uint8_t *source_row = source +
            (size_t)source_y * (size_t)source_stride;
        uint8_t *target_row = target + (size_t)y * (size_t)target_stride;
        for (int32_t x = clip_x; x < clip_x + clip_width; ++x) {
            int32_t source_x = (int32_t)(((int64_t)(x - destination_x) *
                source_width) / destination_width);
            if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_X) {
                source_x = source_width - 1 - source_x;
            }
            uint32_t red;
            uint32_t green;
            uint32_t blue;
            if (source_format == BMX_DISPLAY_PIXEL_FORMAT_RGB565) {
                const uint8_t *pixel = source_row + (size_t)source_x * 2U;
                const uint32_t rgb565 = (uint32_t)pixel[0] |
                    ((uint32_t)pixel[1] << 8);
                red = (rgb565 >> 11) & 0x1fU;
                green = (rgb565 >> 5) & 0x3fU;
                blue = rgb565 & 0x1fU;
                red = (red << 3) | (red >> 2);
                green = (green << 2) | (green >> 4);
                blue = (blue << 3) | (blue >> 2);
            } else {
                const uint8_t *pixel = source_row + (size_t)source_x * 3U;
                red = pixel[0];
                green = pixel[1];
                blue = pixel[2];
            }
            if (tint != 0xffffffU) {
                red = bmx_embedded_display_divide_255(
                    red * ((tint >> 16) & 0xffU) + 127U);
                green = bmx_embedded_display_divide_255(
                    green * ((tint >> 8) & 0xffU) + 127U);
                blue = bmx_embedded_display_divide_255(
                    blue * (tint & 0xffU) + 127U);
            }

            uint8_t *target_pixel = target_row + (x >> 3);
            const uint8_t mask = (uint8_t)(0x80U >> (x & 7));
            if (opacity < 255) {
                const uint32_t destination = (*target_pixel & mask) != 0;
                red = bmx_embedded_display_divide_255(red * (uint32_t)opacity +
                    destination * (uint32_t)(255 - opacity) + 127U);
                green = bmx_embedded_display_divide_255(green * (uint32_t)opacity +
                    destination * (uint32_t)(255 - opacity) + 127U);
                blue = bmx_embedded_display_divide_255(blue * (uint32_t)opacity +
                    destination * (uint32_t)(255 - opacity) + 127U);
            }
            if ((red | green | blue) != 0) *target_pixel |= mask;
            else *target_pixel &= (uint8_t)~mask;
        }
    }
    return 1;
}

int32_t bmx_embedded_display_blit_masked_rgb565(uint8_t *target,
        int32_t target_stride, int32_t target_width, int32_t target_height,
        const uint8_t *source, int32_t source_stride, int32_t source_width,
        int32_t source_height, const uint8_t *mask, int32_t mask_stride,
        int32_t mask_x, int32_t destination_x, int32_t destination_y,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t tint, int32_t opacity,
        int32_t draw_flags) {
    if (!target || !source || !mask || target_stride < target_width * 2 ||
            target_width <= 0 || target_height <= 0 || source_stride < source_width * 2 ||
            source_width <= 0 || source_height <= 0 || mask_stride <= 0 || mask_x < 0 ||
            mask_stride < (mask_x + source_width + 7) / 8 || clip_width <= 0 ||
            clip_height <= 0 || opacity <= 0 || opacity > 255 || clip_x < 0 || clip_y < 0 ||
            clip_x + clip_width > target_width || clip_y + clip_height > target_height ||
            clip_x < destination_x || clip_y < destination_y ||
            clip_x + clip_width > destination_x + source_width ||
            clip_y + clip_height > destination_y + source_height) return 0;

    draw_flags &= BMX_EMBEDDED_IMAGE_FLIP_X | BMX_EMBEDDED_IMAGE_FLIP_Y;

    /* A one-bit sprite mask changes visibility, not colour conversion. For
       opaque tinted RGB565 sprites, cache every possible packed channel result
       once per blit instead of expanding and multiplying each visible pixel. */
    uint16_t red_table[32];
    uint16_t green_table[64];
    uint16_t blue_table[32];
    const int32_t use_tint_tables = opacity == 255 && tint != 0xFFFFFFU;
    if (use_tint_tables) {
        const uint32_t tint_red = (tint >> 16) & 0xFFU;
        const uint32_t tint_green = (tint >> 8) & 0xFFU;
        const uint32_t tint_blue = tint & 0xFFU;
        for (uint32_t value = 0; value < 32U; ++value) {
            const uint32_t expanded = (value << 3) | (value >> 2);
            red_table[value] = (uint16_t)((bmx_embedded_display_divide_255(
                expanded * tint_red + 127U) >> 3) << 11);
            blue_table[value] = (uint16_t)(bmx_embedded_display_divide_255(
                expanded * tint_blue + 127U) >> 3);
        }
        for (uint32_t value = 0; value < 64U; ++value) {
            const uint32_t expanded = (value << 2) | (value >> 4);
            green_table[value] = (uint16_t)((bmx_embedded_display_divide_255(
                expanded * tint_green + 127U) >> 2) << 5);
        }
    }

    for (int32_t y = clip_y; y < clip_y + clip_height; ++y) {
        int32_t source_y = y - destination_y;
        if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_Y) {
            source_y = source_height - 1 - source_y;
        }
        const uint8_t *source_row = source + (size_t)source_y * (size_t)source_stride;
        const uint8_t *mask_row = mask + (size_t)source_y * (size_t)mask_stride;
        uint8_t *target_pixel = target + (size_t)y * (size_t)target_stride +
            (size_t)clip_x * 2U;
        for (int32_t x = clip_x; x < clip_x + clip_width; ++x) {
            int32_t source_x = x - destination_x;
            if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_X) {
                source_x = source_width - 1 - source_x;
            }
            const int32_t mask_bit = mask_x + source_x;
            if (mask_row[mask_bit >> 3] & (uint8_t)(0x80U >> (mask_bit & 7))) {
                const uint8_t *source_pixel = source_row + (size_t)source_x * 2U;
                if (tint == 0xFFFFFFU && opacity == 255) {
                    target_pixel[0] = source_pixel[0];
                    target_pixel[1] = source_pixel[1];
                } else if (use_tint_tables) {
                    const uint32_t source565 = (uint32_t)source_pixel[0] |
                        ((uint32_t)source_pixel[1] << 8);
                    const uint32_t output565 = red_table[source565 >> 11] |
                        green_table[(source565 >> 5) & 0x3FU] |
                        blue_table[source565 & 0x1FU];
                    target_pixel[0] = (uint8_t)output565;
                    target_pixel[1] = (uint8_t)(output565 >> 8);
                } else {
                    const uint32_t source565 = (uint32_t)source_pixel[0] |
                        ((uint32_t)source_pixel[1] << 8);
                    uint32_t red = (source565 >> 11) & 0x1FU;
                    uint32_t green = (source565 >> 5) & 0x3FU;
                    uint32_t blue = source565 & 0x1FU;
                    red = (red << 3) | (red >> 2);
                    green = (green << 2) | (green >> 4);
                    blue = (blue << 3) | (blue >> 2);
                    if (tint != 0xFFFFFFU) {
                        red = bmx_embedded_display_divide_255(
                            red * ((tint >> 16) & 0xFFU) + 127U);
                        green = bmx_embedded_display_divide_255(
                            green * ((tint >> 8) & 0xFFU) + 127U);
                        blue = bmx_embedded_display_divide_255(
                            blue * (tint & 0xFFU) + 127U);
                    }
                    if (opacity < 255) {
                        const uint32_t target565 = (uint32_t)target_pixel[0] |
                            ((uint32_t)target_pixel[1] << 8);
                        uint32_t target_red = (target565 >> 11) & 0x1FU;
                        uint32_t target_green = (target565 >> 5) & 0x3FU;
                        uint32_t target_blue = target565 & 0x1FU;
                        target_red = (target_red << 3) | (target_red >> 2);
                        target_green = (target_green << 2) | (target_green >> 4);
                        target_blue = (target_blue << 3) | (target_blue >> 2);
                        red = bmx_embedded_display_divide_255(red * (uint32_t)opacity +
                            target_red * (uint32_t)(255 - opacity) + 127U);
                        green = bmx_embedded_display_divide_255(green * (uint32_t)opacity +
                            target_green * (uint32_t)(255 - opacity) + 127U);
                        blue = bmx_embedded_display_divide_255(blue * (uint32_t)opacity +
                            target_blue * (uint32_t)(255 - opacity) + 127U);
                    }
                    const uint32_t output565 = ((red >> 3) << 11) |
                        ((green >> 2) << 5) | (blue >> 3);
                    target_pixel[0] = (uint8_t)output565;
                    target_pixel[1] = (uint8_t)(output565 >> 8);
                }
            }
            target_pixel += 2;
        }
    }
    return 1;
}

int32_t bmx_embedded_display_blit_rgb565(uint8_t *target,
        int32_t target_stride, int32_t target_width, int32_t target_height,
        const uint8_t *source, int32_t source_stride, int32_t source_width,
        int32_t source_height, int32_t source_format, int32_t destination_x,
        int32_t destination_y, int32_t destination_width, int32_t destination_height,
        int32_t clip_x, int32_t clip_y, int32_t clip_width,
        int32_t clip_height, uint32_t tint, int32_t opacity,
        int32_t draw_flags) {
    const int32_t source_bytes_per_pixel = source_format ==
        BMX_DISPLAY_PIXEL_FORMAT_RGB565 ? 2 : 3;
    if (!target || !source || target_stride <= 0 || target_width <= 0 ||
            target_height <= 0 || source_stride <= 0 || source_width <= 0 ||
            source_height <= 0 || destination_width <= 0 ||
            destination_height <= 0 || clip_width <= 0 || clip_height <= 0 ||
            (source_format != BMX_DISPLAY_PIXEL_FORMAT_RGB565 &&
                source_format != BMX_DISPLAY_PIXEL_FORMAT_RGB888) ||
            target_stride < target_width * 2 ||
            source_stride < source_width * source_bytes_per_pixel ||
            opacity <= 0 || opacity > 255 ||
            clip_x < 0 || clip_y < 0 || clip_x + clip_width > target_width ||
            clip_y + clip_height > target_height || clip_x < destination_x ||
            clip_y < destination_y ||
            clip_x + clip_width > destination_x + destination_width ||
            clip_y + clip_height > destination_y + destination_height) return 0;

    draw_flags &= BMX_EMBEDDED_IMAGE_FLIP_X | BMX_EMBEDDED_IMAGE_FLIP_Y;
    if (bmx_embedded_display_blit_rgb565_accelerator &&
            bmx_embedded_display_blit_rgb565_accelerator(target,
                target_stride, target_width, target_height, source,
                source_stride, source_width, source_height, source_format,
                destination_x, destination_y, destination_width, destination_height,
                clip_x, clip_y, clip_width, clip_height, tint, opacity,
                draw_flags)) return 1;

    if (source_format == BMX_DISPLAY_PIXEL_FORMAT_RGB565 && tint == 0xFFFFFFU &&
            opacity == 255 && destination_width == source_width &&
            destination_height == source_height && draw_flags == 0) {
        const int32_t source_x = clip_x - destination_x;
        const int32_t source_y = clip_y - destination_y;
        const size_t row_bytes = (size_t)clip_width * 2U;
        uint8_t *out = target + (size_t)clip_y * (size_t)target_stride +
            (size_t)clip_x * 2U;
        const uint8_t *in = source + (size_t)source_y * (size_t)source_stride +
            (size_t)source_x * 2U;
        for (int32_t row = 0; row < clip_height; ++row) {
            memcpy(out, in, row_bytes);
            out += target_stride;
            in += source_stride;
        }
        return 1;
    }

    const int32_t first_source_x = (int32_t)(((int64_t)(clip_x - destination_x) *
        source_width) / destination_width);
    const int32_t first_source_x_remainder = (int32_t)(
        ((int64_t)(clip_x - destination_x) * source_width) % destination_width);
    const int32_t source_x_step = source_width / destination_width;
    const int32_t source_x_step_remainder = source_width % destination_width;
    int32_t source_y = (int32_t)(((int64_t)(clip_y - destination_y) *
        source_height) / destination_height);
    int32_t source_y_remainder = (int32_t)(
        ((int64_t)(clip_y - destination_y) * source_height) % destination_height);
    const int32_t source_y_step = source_height / destination_height;
    const int32_t source_y_step_remainder = source_height % destination_height;

    /* Preserve packed RGB565 values directly when scaling or mirroring does
       not require tinting or compositing. Incremental nearest-neighbour
       coordinates avoid a 64-bit division for every destination pixel. */
    if (source_format == BMX_DISPLAY_PIXEL_FORMAT_RGB565 &&
            tint == 0xFFFFFFU && opacity == 255) {
        for (int32_t y = clip_y; y < clip_y + clip_height; ++y) {
            int32_t sampled_y = source_y;
            if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_Y) {
                sampled_y = source_height - 1 - sampled_y;
            }
            const uint8_t *in = source +
                (size_t)sampled_y * (size_t)source_stride;
            uint8_t *out = target + (size_t)y * (size_t)target_stride +
                (size_t)clip_x * 2U;
            int32_t source_x = first_source_x;
            int32_t source_x_remainder = first_source_x_remainder;
            for (int32_t x = 0; x < clip_width; ++x) {
                int32_t sampled_x = source_x;
                if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_X) {
                    sampled_x = source_width - 1 - sampled_x;
                }
                const uint8_t *pixel = in + (size_t)sampled_x * 2U;
                out[0] = pixel[0];
                out[1] = pixel[1];
                out += 2;
                source_x += source_x_step;
                source_x_remainder += source_x_step_remainder;
                if (source_x_remainder >= destination_width) {
                    ++source_x;
                    source_x_remainder -= destination_width;
                }
            }
            source_y += source_y_step;
            source_y_remainder += source_y_step_remainder;
            if (source_y_remainder >= destination_height) {
                ++source_y;
                source_y_remainder -= destination_height;
            }
        }
        return 1;
    }

    /* With opaque RGB565 tinting, all source channel results are determined
       by 32, 64, and 32 possible packed values. Build those tiny tables once
       per blit and keep the inner loop to extraction, lookup, and stores. */
    if (source_format == BMX_DISPLAY_PIXEL_FORMAT_RGB565 && opacity == 255) {
        uint16_t red_table[32];
        uint16_t green_table[64];
        uint16_t blue_table[32];
        const uint32_t tint_red = (tint >> 16) & 0xFFU;
        const uint32_t tint_green = (tint >> 8) & 0xFFU;
        const uint32_t tint_blue = tint & 0xFFU;
        for (uint32_t value = 0; value < 32U; ++value) {
            const uint32_t expanded = (value << 3) | (value >> 2);
            red_table[value] = (uint16_t)((bmx_embedded_display_divide_255(
                expanded * tint_red + 127U) >> 3) << 11);
            blue_table[value] = (uint16_t)(bmx_embedded_display_divide_255(
                expanded * tint_blue + 127U) >> 3);
        }
        for (uint32_t value = 0; value < 64U; ++value) {
            const uint32_t expanded = (value << 2) | (value >> 4);
            green_table[value] = (uint16_t)((bmx_embedded_display_divide_255(
                expanded * tint_green + 127U) >> 2) << 5);
        }

        for (int32_t y = clip_y; y < clip_y + clip_height; ++y) {
            int32_t sampled_y = source_y;
            if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_Y) {
                sampled_y = source_height - 1 - sampled_y;
            }
            const uint8_t *in = source +
                (size_t)sampled_y * (size_t)source_stride;
            uint8_t *out = target + (size_t)y * (size_t)target_stride +
                (size_t)clip_x * 2U;
            int32_t source_x = first_source_x;
            int32_t source_x_remainder = first_source_x_remainder;
            for (int32_t x = 0; x < clip_width; ++x) {
                int32_t sampled_x = source_x;
                if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_X) {
                    sampled_x = source_width - 1 - sampled_x;
                }
                const uint8_t *pixel = in + (size_t)sampled_x * 2U;
                const uint32_t source565 = (uint32_t)pixel[0] |
                    ((uint32_t)pixel[1] << 8);
                const uint16_t output565 = (uint16_t)(
                    red_table[(source565 >> 11) & 0x1FU] |
                    green_table[(source565 >> 5) & 0x3FU] |
                    blue_table[source565 & 0x1FU]);
                out[0] = (uint8_t)output565;
                out[1] = (uint8_t)(output565 >> 8);
                out += 2;
                source_x += source_x_step;
                source_x_remainder += source_x_step_remainder;
                if (source_x_remainder >= destination_width) {
                    ++source_x;
                    source_x_remainder -= destination_width;
                }
            }
            source_y += source_y_step;
            source_y_remainder += source_y_step_remainder;
            if (source_y_remainder >= destination_height) {
                ++source_y;
                source_y_remainder -= destination_height;
            }
        }
        return 1;
    }

    for (int32_t y = clip_y; y < clip_y + clip_height; ++y) {
        int32_t sampled_y = source_y;
        if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_Y) {
            sampled_y = source_height - 1 - sampled_y;
        }
        uint8_t *out = target + (size_t)y * (size_t)target_stride +
            (size_t)clip_x * 2U;
        const uint8_t *in = source +
            (size_t)sampled_y * (size_t)source_stride;
        int32_t source_x = first_source_x;
        int32_t source_x_remainder = first_source_x_remainder;
        for (int32_t x = clip_x; x < clip_x + clip_width; ++x) {
            int32_t sampled_x = source_x;
            if (draw_flags & BMX_EMBEDDED_IMAGE_FLIP_X) {
                sampled_x = source_width - 1 - sampled_x;
            }
            uint32_t red;
            uint32_t green;
            uint32_t blue;
            if (source_format == BMX_DISPLAY_PIXEL_FORMAT_RGB565) {
                const uint8_t *pixel = in + (size_t)sampled_x * 2U;
                const uint32_t rgb565 = (uint32_t)pixel[0] |
                    ((uint32_t)pixel[1] << 8);
                red = (rgb565 >> 11) & 0x1FU;
                green = (rgb565 >> 5) & 0x3FU;
                blue = rgb565 & 0x1FU;
                red = (red << 3) | (red >> 2);
                green = (green << 2) | (green >> 4);
                blue = (blue << 3) | (blue >> 2);
            } else {
                const uint8_t *pixel = in + (size_t)sampled_x * 3U;
                red = pixel[0];
                green = pixel[1];
                blue = pixel[2];
            }
            if (tint != 0xFFFFFFU) {
                red = bmx_embedded_display_divide_255(
                    red * ((tint >> 16) & 0xFFU) + 127U);
                green = bmx_embedded_display_divide_255(
                    green * ((tint >> 8) & 0xFFU) + 127U);
                blue = bmx_embedded_display_divide_255(
                    blue * (tint & 0xFFU) + 127U);
            }
            if (opacity < 255) {
                const uint32_t target565 = (uint32_t)out[0] |
                    ((uint32_t)out[1] << 8);
                uint32_t target_red = (target565 >> 11) & 0x1FU;
                uint32_t target_green = (target565 >> 5) & 0x3FU;
                uint32_t target_blue = target565 & 0x1FU;
                target_red = (target_red << 3) | (target_red >> 2);
                target_green = (target_green << 2) | (target_green >> 4);
                target_blue = (target_blue << 3) | (target_blue >> 2);
                red = bmx_embedded_display_divide_255(red * (uint32_t)opacity +
                    target_red * (uint32_t)(255 - opacity) + 127U);
                green = bmx_embedded_display_divide_255(green * (uint32_t)opacity +
                    target_green * (uint32_t)(255 - opacity) + 127U);
                blue = bmx_embedded_display_divide_255(blue * (uint32_t)opacity +
                    target_blue * (uint32_t)(255 - opacity) + 127U);
            }
            const uint32_t rgb565 = ((red >> 3) << 11) |
                ((green >> 2) << 5) | (blue >> 3);
            out[0] = (uint8_t)rgb565;
            out[1] = (uint8_t)(rgb565 >> 8);
            out += 2;
            source_x += source_x_step;
            source_x_remainder += source_x_step_remainder;
            if (source_x_remainder >= destination_width) {
                ++source_x;
                source_x_remainder -= destination_width;
            }
        }
        source_y += source_y_step;
        source_y_remainder += source_y_step_remainder;
        if (source_y_remainder >= destination_height) {
            ++source_y;
            source_y_remainder -= destination_height;
        }
    }
    return 1;
}

/* Both pointers start inside their validated rasters. The caller clips the
   destination window and sets the inverse sample at its first pixel centre. */
void bmx_embedded_sample_opaque565(uint8_t *dst, int stride, int big_endian,
        int columns, int rows, const uint8_t *src, int src_stride, int src_format,
        int width, int height, int64_t row_u, int64_t row_v, int c, int s,
        int flags, uint32_t key) {
    const uint64_t limit_u = (uint64_t)width << 16;
    const uint64_t limit_v = (uint64_t)height << 16;
    if (key != UINT32_MAX) key &= 0xffffff;
    for (int y = 0; y < rows; ++y, row_u += s, row_v += c) {
        uint8_t *out = dst + (size_t)y * stride;
        int64_t u = row_u, v = row_v;
        for (int x = 0; x < columns; ++x, out += 2, u += c, v -= s) {
            if ((uint64_t)u >= limit_u || (uint64_t)v >= limit_v) continue;
            int sx = (int)(u >> 16), sy = (int)(v >> 16);
            if (flags & BMX_EMBEDDED_IMAGE_FLIP_X) sx = width - 1 - sx;
            if (flags & BMX_EMBEDDED_IMAGE_FLIP_Y) sy = height - 1 - sy;
            const uint8_t *row = src + (size_t)sy * src_stride;
            uint16_t packed;
            if (src_format == BMX_DISPLAY_PIXEL_FORMAT_RGB888) {
                const uint8_t *p = row + sx * 3;
                uint32_t rgb = ((uint32_t)p[0] << 16) | ((uint32_t)p[1] << 8) | p[2];
                if (rgb == key) continue;
                packed = (uint16_t)(((p[0] & 248) << 8) | ((p[1] & 252) << 3) | (p[2] >> 3));
            } else {
                const uint8_t *p = row + sx * 2;
                packed = (uint16_t)(p[0] | ((unsigned)p[1] << 8));
                if (key != UINT32_MAX) {
                    unsigned r = packed >> 11, g = (packed >> 5) & 63, b = packed & 31;
                    unsigned rgb = (((r << 3) | (r >> 2)) << 16) |
                        (((g << 2) | (g >> 4)) << 8) | (b << 3) | (b >> 2);
                    if (rgb == key) continue;
                }
            }
            out[big_endian] = (uint8_t)packed;
            out[1 - big_endian] = (uint8_t)(packed >> 8);
        }
    }
}
