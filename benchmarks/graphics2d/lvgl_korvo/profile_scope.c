/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include "profile_scope.h"
#include "esp_cpu.h"
#include "sdkconfig.h"
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#if CONFIG_PM_ENABLE || CONFIG_ESP_DEFAULT_CPU_FREQ_MHZ != 320
#error Cycle timings require the fixed 320 MHz benchmark configuration
#endif

/* Both renderers execute on the main task, including LVGL's sole SW draw unit.
   Charge each interval to its innermost scope, even if submission immediately
   dispatches an older task belonging to a different widget. */
extern int korvo_probes_enabled;
static int active = -1;
static uint32_t previous_cycle;
static uint32_t cycles[K_COST_COUNT];
static uint32_t calls[K_COST_COUNT];

static void switch_to(int next) {
    uint32_t now = esp_cpu_get_cycle_count();
    cycles[active] += now - previous_cycle;
    previous_cycle = now;
    active = next;
}

int korvo_profile_begin(void) {
    if (!korvo_probes_enabled) return 0;
    memset(cycles, 0, sizeof cycles);
    memset(calls, 0, sizeof calls);
    active = K_OTHER;
    previous_cycle = esp_cpu_get_cycle_count();
    return 0;
}

int korvo_profile_enter(int category) {
    int previous = active;
    if (previous >= 0) {
        switch_to(category);
        ++calls[category];
    }
    return previous;
}

void korvo_profile_leave(int *previous) {
    if (*previous >= 0) switch_to(*previous);
}

void korvo_profile_end(int *frame) {
    (void)frame;
    if (active >= 0) switch_to(-1);
}

void korvo_profile_report(void) {
    /* After the timed update, before hashing. Preserve cycles for aggregation. */
    if (!korvo_probes_enabled) return;
    printf("COST");
    static const char *names[] = {"other", "arc", "chart", "text", "fill",
        "arc_draw", "chart_draw", "text_draw", "fill_draw"};
    for (int i = 0; i < K_COST_COUNT; ++i)
        printf(",%s=%lu,%s_calls=%lu", names[i], (unsigned long)cycles[i],
               names[i], (unsigned long)calls[i]);
    printf("\n");
}
