/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include "esp_attr.h"
#include <stdint.h>

static DRAM_ATTR uint32_t refreshes;
_Static_assert(__atomic_always_lock_free(sizeof(refreshes), 0), "Requires lock-free VSYNC counter");

void IRAM_ATTR bmx_esp32_rgb_trace_vsync(void) {
    /* Only the panel ISR writes this counter. */
    uint32_t last = __atomic_load_n(&refreshes, __ATOMIC_RELAXED);
    __atomic_store_n(&refreshes, last + 1, __ATOMIC_RELAXED);
}

uint32_t korvo_vsync_count(void) {
    return __atomic_load_n(&refreshes, __ATOMIC_RELAXED);
}
