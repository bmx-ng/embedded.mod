/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <string.h>
#include "esp_heap_caps.h"
#include "esp_memory_utils.h"

void *korvo_allocate_strip(int bytes) {
    return heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
}

void korvo_free_strip(void *strip) {
    heap_caps_free(strip);
}

int korvo_is_psram(const void *pixels) {
    return esp_ptr_external_ram(pixels);
}

void korvo_copy_strip(uint8_t *dst, int dst_stride, const uint8_t *src,
                      int src_stride, int row_bytes, int rows) {
    if (row_bytes == src_stride && row_bytes == dst_stride) {
        memcpy(dst, src, (size_t)row_bytes * rows);
        return;
    }
    for (int y = 0; y < rows; ++y) {
        memcpy(dst + (size_t)y * dst_stride, src + (size_t)y * src_stride, row_bytes);
    }
}

uint32_t korvo_frame_hash(const uint8_t *src, int bytes) {
    uint32_t hash = 2166136261u;
    for (int i = 0; i < bytes; ++i) hash = (hash ^ src[i]) * 16777619u;
    return hash;
}
