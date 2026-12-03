/* Run alongside drivers.mod/displays.mod/st77916.mod/native/rgb565_wire.c. */
#include <assert.h>
#include <stdint.h>
#include <string.h>

void bmx_st77916_pack_rgb565(uint8_t *, const uint8_t *, int, int, int);

int main(void) {
    enum { rows = 3, capacity = 128 };
    _Alignas(4) uint8_t source[capacity], output[capacity], expected[capacity];
    for (int i = 0; i < capacity; ++i) source[i] = (uint8_t)(i * 31);
    for (int width = 1; width <= 9; ++width) {
        for (int padding = 0; padding <= 3; ++padding) {
            int stride = width * 2 + padding;
            for (int src = 0; src < 4; ++src) {
                for (int dst = 0; dst < 4; ++dst) {
                    memset(output, 0xa5, sizeof(output));
                    memset(expected, 0xa5, sizeof(expected));
                    for (int y = 0; y < rows; ++y) {
                        for (int x = 0; x < width * 2; ++x) {
                            expected[dst + y * width * 2 + x] = source[src + y * stride + (x ^ 1)];
                        }
                    }
                    bmx_st77916_pack_rgb565(output + dst, source + src, stride, width * 2, rows);
                    assert(memcmp(output, expected, sizeof(output)) == 0);
                }
            }
        }
    }
    return 0;
}
