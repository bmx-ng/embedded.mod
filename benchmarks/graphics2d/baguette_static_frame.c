/* Shared pixel storage for the strip-size sweep on the Baguette S3 without PSRAM. */
#include <stdint.h>

static uint16_t frame[360 * 180];

void *baguette_benchmark_frame(void) {
    return frame;
}
