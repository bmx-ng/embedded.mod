/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "../ui.mod/cache.mod/native/ui_cache.c"

int main(void) {
    enum { width = 37, rows = 5, pitch = 84 };
    uint8_t src[rows*pitch], dst[rows*pitch], cache[width*rows*4+1];
    for (int span = 1; span <= width; ++span) {
        memset(src, 0xa5, sizeof src);
        for (int y = 0; y < rows; ++y) {
            for (int x = 0; x < width; ++x) {
                uint16_t pixel = (uint16_t)(y*1000 + x/span);
                memcpy(src+y*pitch+2+2*x, &pixel, 2);
            }
        }
        int n = bmx_ui_cache_pack(cache+1, sizeof cache-1, src+2, pitch, width, rows);
        assert(n == 4*rows*((width+span-1)/span));
        assert(!bmx_ui_cache_pack(cache+1, n-1, src+2, pitch, width, rows));
        memset(dst, 0xa5, sizeof dst);
        assert(bmx_ui_cache_unpack(cache+1, n, dst+2, pitch, width, rows));
        assert(!memcmp(src,dst,sizeof dst));
        assert(!bmx_ui_cache_unpack(cache+1, n-1, dst+2, pitch, width, rows));
        memset(cache+1, 0, 2);
        assert(!bmx_ui_cache_unpack(cache+1, n, dst+2, pitch, width, rows));
        memset(cache+1, 0xff, 2);
        assert(!bmx_ui_cache_unpack(cache+1, n, dst+2, pitch, width, rows));
    }
    /* Change a band with a nonempty prefix and suffix, grow it to
     * exact capacity, then shrink it back. Check untouched padding. */
    memset(src, 0, sizeof src);
    int used = bmx_ui_cache_pack(cache+1, rows*4, src+2, pitch, width, rows);
    int limit = 4*(rows-2+2*width);
    for (int y = 1; y <= 2; ++y)
        for (int x = 0; x < width; ++x) src[y*pitch+2+x*2] = (uint8_t)x;
    assert(!bmx_ui_cache_patch(cache+1,limit-1,used,src+2,pitch,width,rows,1,2));
    memset(dst,0,sizeof dst);
    used = bmx_ui_cache_pack(cache+1,rows*4,dst+2,pitch,width,rows);
    used = bmx_ui_cache_patch(cache+1,limit,used,src+2,pitch,width,rows,1,2);
    assert(used == limit);
    assert(bmx_ui_cache_unpack(cache+1,used,dst+2,pitch,width,rows));
    assert(!memcmp(src,dst,sizeof dst));
    memset(src,0,sizeof src);
    used = bmx_ui_cache_patch(cache+1,limit,used,src+2,pitch,width,rows,1,2);
    assert(used == rows*4);
    assert(bmx_ui_cache_unpack(cache+1,used,dst+2,pitch,width,rows));
    assert(!memcmp(src,dst,sizeof dst));
    assert(!bmx_ui_cache_patch(cache+1,limit,used,src+2,pitch,width,rows,4,2));
    assert(!bmx_ui_cache_patch(cache+1,limit,used-1,src+2,pitch,width,rows,4,1));
    puts("UI RGB565 cache: PASS");
}
