/* SPDX-License-Identifier: Zlib */
#include <assert.h>
#include "../drivers.mod/displays.mod/sharpmemory.mod/native/rows.h"

/* Decode the payload as a panel would, independently of the encoder. */
static void apply(uint8_t *panel, const uint8_t *packet, int length, uint8_t addr) {
    for (int pos = 0; pos < length; pos += 52) {
        int y = 0;
        for (int bit = 0; bit < 8; ++bit) y = 2 * y + ((addr >> bit) & 1);
        assert(y > 0 && y <= 240 && packet[pos + 50] == 0);
        memcpy(panel + (y - 1) * 50, packet + pos, 50);
        addr = packet[pos + 51];
    }
    assert(addr == 0);
}

int main(void) {
    uint8_t panel[12000], shadow[12000], src[240][57], packet[12480], first;
    memset(src, 42, sizeof(src));
    int len = sharp_pack_rows(packet, shadow, 50, src[0], 57, 0, 240, NULL, 0, &first);
    assert(len == 12480);
    apply(panel, packet, len, first);
    for (int y = 0; y < 240; ++y) assert(!memcmp(panel + y * 50, src[y], 50));
    for (int y = 0; y < 240; ++y) {
        src[y][49] ^= 0x81;
        src[y][50] ^= 0xff; /* Padding must never go on the wire. */
        len = sharp_pack_rows(packet, shadow, 50, src[0], 57, 0, 240, NULL, 1, &first);
        assert(len == 52);
        apply(panel, packet, len, first);
        assert(!memcmp(panel + y * 50, src[y], 50));
    }
    uint8_t mask[30] = {0};
    mask[1] = 0x21;
    src[8][0] = 10;
    src[13][0] = 11;
    len = sharp_pack_rows(packet, shadow, 50, src[8], 57, 8, 6, mask, 0, &first);
    assert(len == 104);
    apply(panel, packet, len, first);
    assert(panel[8 * 50] == 10 && panel[13 * 50] == 11);
    assert(sharp_pack_rows(packet, shadow, 50, src[0], 57, 0, 240, NULL, 1, &first) == 0);
}
