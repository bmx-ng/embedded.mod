/* SPDX-License-Identifier: Zlib */
#pragma once
#include <stdint.h>
#include <string.h>

static uint8_t row_address(unsigned row) {
    unsigned value = row + 1;
    value = ((value & 0x55) << 1) | ((value >> 1) & 0x55);
    value = ((value & 0x33) << 2) | ((value >> 2) & 0x33);
    return (uint8_t)((value << 4) | (value >> 4));
}

/* SPI command and address phases carry the first two bytes. The final
 * zero in each record becomes the following row address if one is added. */
static int sharp_pack_rows(uint8_t *packet, uint8_t *image, int row_bytes,
        const uint8_t *pixels, int stride, int top, int rows,
        const uint8_t *mask, int compare, uint8_t *first) {
    int length = 0;
    *first = 0;
    for (int i = 0; i < rows; ++i) {
        int y = top + i;
        if (mask && !(mask[y / 8] & (1u << (y % 8)))) continue;
        const uint8_t *src = pixels + (size_t)i * stride;
        uint8_t *shadow = image + y * row_bytes;
        if (compare && !memcmp(shadow, src, row_bytes)) continue;
        if (length) packet[length - 1] = row_address(y);
        else *first = row_address(y);
        memcpy(packet + length, src, row_bytes);
        memcpy(shadow, src, row_bytes);
        length += row_bytes + 2;
        packet[length - 2] = 0;
        packet[length - 1] = 0;
    }
    return length;
}
