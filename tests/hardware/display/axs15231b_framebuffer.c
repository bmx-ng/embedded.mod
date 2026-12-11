/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include "esp_heap_caps.h"

/* This fixture retains its raster for the lifetime of the demo. The managed
   heap remains in internal SRAM so the two transfer arrays can use SPI DMA. */
void *bmx_jc3248w535c_allocate_frame(void) {
    return heap_caps_calloc(320 * 480, 2, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
}
