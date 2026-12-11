/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include "esp_timer.h"

static int64_t started;
static uint32_t wait_us;

void bmx_esp32_rgb_trace_frame_wait(int entering) {
    if (entering) started = esp_timer_get_time();
    else wait_us = (uint32_t)(esp_timer_get_time() - started);
}

uint32_t korvo_frame_wait_us(void) { return wait_us; }

static int64_t preserve_start;
static uint32_t preserve_us;

void bmx_esp32_rgb_trace_preserve(int entering) {
    if (entering) preserve_start = esp_timer_get_time();
    else preserve_us = (uint32_t)(esp_timer_get_time() - preserve_start);
}

uint32_t korvo_preserve_us(void) { return preserve_us; }
