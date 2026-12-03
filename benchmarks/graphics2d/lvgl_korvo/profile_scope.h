/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#ifndef KORVO_DASHBOARD_PROFILE_SCOPE_H
#define KORVO_DASHBOARD_PROFILE_SCOPE_H

enum korvo_cost {
    K_OTHER, K_ARC, K_CHART, K_TEXT, K_FILL,
    K_ARC_RASTER, K_CHART_RASTER, K_TEXT_RASTER, K_FILL_RASTER, K_COST_COUNT
};

int korvo_profile_enter(int category);
void korvo_profile_leave(int *previous);
int korvo_profile_begin(void);
void korvo_profile_end(int *frame);
void korvo_profile_report(void);
int korvo_profile_line_owner(const void *obj);

#define KORVO_SCOPE(category) \
    int korvo_previous __attribute__((cleanup(korvo_profile_leave))) = korvo_profile_enter(category)
#define KORVO_FRAME() \
    int korvo_frame __attribute__((cleanup(korvo_profile_end))) = korvo_profile_begin()

#endif
