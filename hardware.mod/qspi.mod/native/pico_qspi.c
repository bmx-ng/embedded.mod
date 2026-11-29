/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <stdlib.h>
#include "hardware/clocks.h"
#include "hardware/dma.h"
#include "hardware/gpio.h"
#include "hardware/pio.h"
#include "hardware/pio_instructions.h"
#include "hardware/regs/pio.h"
#include "pico/time.h"

typedef struct {
    PIO pio;
    int sm, dma, offset;
    int32_t max_transfer;
    bool pending;
    uint32_t frequency;
    uint64_t deadline;
    uint clock, data, cs;
    uint32_t write_half_period, read_half_period;
    float divider;
    uint16_t instructions[2];
    pio_program_t program;
} bmx_qspi_t;

static void sio_output(uint pin, bool value) {
    gpio_set_function(pin, GPIO_FUNC_SIO);
    gpio_put(pin, value);
    gpio_set_dir(pin, GPIO_OUT);
}

static void sio_mode(bmx_qspi_t *bus) {
    sio_output(bus->clock, false);
    sio_output(bus->data, false);
    for (uint i = 1; i < 4; ++i) {
        gpio_set_function(bus->data + i, GPIO_FUNC_SIO);
        gpio_set_dir(bus->data + i, GPIO_IN);
    }
}

static void pulse(bmx_qspi_t *bus, uint32_t half_period) {
    busy_wait_at_least_cycles(half_period);
    gpio_put(bus->clock, true);
    busy_wait_at_least_cycles(half_period);
    gpio_put(bus->clock, false);
}

static void write_byte(bmx_qspi_t *bus, uint8_t value, uint32_t half_period) {
    for (uint8_t mask = 0x80; mask; mask >>= 1) {
        gpio_put(bus->data, (value & mask) != 0);
        pulse(bus, half_period);
    }
}

static void prefix(bmx_qspi_t *bus, uint32_t opcode, uint32_t address, uint32_t half_period) {
    gpio_put(bus->cs, false);
    write_byte(bus, (uint8_t)opcode, half_period);
    write_byte(bus, (uint8_t)(address >> 16), half_period);
    write_byte(bus, (uint8_t)(address >> 8), half_period);
    write_byte(bus, (uint8_t)address, half_period);
}

static int write_quad(bmx_qspi_t *bus, const uint8_t *data, size_t length) {
    pio_sm_config config = pio_get_default_sm_config();
    sm_config_set_wrap(&config, bus->offset, bus->offset + 1);
    sm_config_set_sideset(&config, 1, false, false);
    sm_config_set_sideset_pins(&config, bus->clock);
    sm_config_set_out_pins(&config, bus->data, 4);
    sm_config_set_out_shift(&config, false, true, 8);
    sm_config_set_fifo_join(&config, PIO_FIFO_JOIN_TX);
    sm_config_set_clkdiv(&config, bus->divider);
    if (pio_sm_init(bus->pio, bus->sm, bus->offset, &config) < 0) return 0;
    const uint32_t mask = (1u << bus->clock) | (15u << bus->data);
    pio_sm_set_pins_with_mask(bus->pio, bus->sm, 0, mask);
    pio_sm_set_pindirs_with_mask(bus->pio, bus->sm, mask, mask);
    pio_gpio_init(bus->pio, bus->clock);
    for (uint i = 0; i < 4; ++i) pio_gpio_init(bus->pio, bus->data + i);

    dma_channel_config dma_config = dma_channel_get_default_config(bus->dma);
    channel_config_set_transfer_data_size(&dma_config, DMA_SIZE_8);
    channel_config_set_read_increment(&dma_config, true);
    channel_config_set_write_increment(&dma_config, false);
    channel_config_set_dreq(&dma_config, pio_get_dreq(bus->pio, bus->sm, true));
    const uint32_t stall = 1u << (PIO_FDEBUG_TXSTALL_LSB + bus->sm);
    bus->pio->fdebug = stall;
    dma_channel_configure(bus->dma, &dma_config, &bus->pio->txf[bus->sm],
        data, length, true);
    pio_sm_set_enabled(bus->pio, bus->sm, true);
    /* Four data lanes consume two clocks per byte. Allow twice the nominal
       wire time plus scheduling margin before recovering a stalled transfer. */
    bus->deadline = time_us_64() + 100000 + (4000000ULL * length) / bus->frequency;
    bus->pending = true;
    return 1;
}

int32_t bmx_embedded_qspi_finish(void *handle) {
    bmx_qspi_t *bus = handle;
    if (!bus || !bus->pending) return 0;
    while (dma_channel_is_busy(bus->dma) && time_us_64() < bus->deadline)
        tight_loop_contents();
    bool ok = !dma_channel_is_busy(bus->dma);
    if (!ok) dma_channel_abort(bus->dma);
    const uint32_t stall = 1u << (PIO_FDEBUG_TXSTALL_LSB + bus->sm);
    bus->pio->fdebug = stall;
    bus->deadline = time_us_64() + 100000 + 32000000ULL / bus->frequency;
    while (ok && !(bus->pio->fdebug & stall)) {
        ok = time_us_64() < bus->deadline;
        tight_loop_contents();
    }
    pio_sm_set_enabled(bus->pio, bus->sm, false);
    sio_mode(bus);
    gpio_put(bus->cs, true);
    bus->pending = false;
    return ok;
}

void *bmx_embedded_qspi_create(int32_t controller, int32_t clock, int32_t io0,
        int32_t io1, int32_t io2, int32_t io3, int32_t cs, uint32_t frequency,
        int32_t max_transfer, uint32_t read_frequency) {
    /* RP2350 reserves the top four count bits for DMA transfer modes. */
    if (max_transfer <= 0 || max_transfer > 0x0fffffff || controller < 0 || controller >= NUM_PIOS || !frequency ||
            frequency > clock_get_hz(clk_sys) / 2 || !read_frequency ||
            read_frequency > clock_get_hz(clk_sys) / 2 || io0 < 0 || io0 > 26 ||
            io1 != io0 + 1 || io2 != io0 + 2 || io3 != io0 + 3 ||
            clock < 0 || clock >= 30 || cs < 0 || cs >= 30 || cs == clock ||
            (clock >= io0 && clock <= io3) || (cs >= io0 && cs <= io3)) return NULL;
    bmx_qspi_t *bus = calloc(1, sizeof(*bus));
    if (!bus) return NULL;
    bus->pio = pio_get_instance(controller);
#if PICO_PIO_VERSION > 0
    if (pio_get_gpio_base(bus->pio) != 0) { free(bus); return NULL; }
#endif
    bus->max_transfer = max_transfer;
    bus->frequency = frequency;
    bus->clock = clock;
    bus->data = io0;
    bus->cs = cs;
    bus->divider = (float)clock_get_hz(clk_sys) / (2.0f * frequency);
    if (bus->divider > 65535.0f) { free(bus); return NULL; }
    bus->read_half_period = (clock_get_hz(clk_sys) + 2u * read_frequency - 1) / (2u * read_frequency);
    bus->write_half_period = (clock_get_hz(clk_sys) + 2u * frequency - 1) / (2u * frequency);
    bus->instructions[0] = pio_encode_out(pio_pins, 4) | pio_encode_sideset(1, 0);
    bus->instructions[1] = pio_encode_nop() | pio_encode_sideset(1, 1);
    bus->program = (pio_program_t){.instructions = bus->instructions, .length = 2, .origin = -1};
    bus->sm = pio_claim_unused_sm(bus->pio, false);
    if (bus->sm < 0) { free(bus); return NULL; }
    bus->offset = pio_add_program(bus->pio, &bus->program);
    if (bus->offset < 0) { pio_sm_unclaim(bus->pio, bus->sm); free(bus); return NULL; }
    bus->dma = dma_claim_unused_channel(false);
    if (bus->dma < 0) {
        pio_remove_program(bus->pio, &bus->program, bus->offset);
        pio_sm_unclaim(bus->pio, bus->sm);
        free(bus);
        return NULL;
    }
    sio_output(bus->cs, true);
    sio_mode(bus);
    return bus;
}

int32_t bmx_embedded_qspi_begin_quad(void *handle, uint32_t opcode, uint32_t address,
        const uint8_t *data, int32_t length) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || !data || length <= 0 || length > bus->max_transfer) return 0;
    prefix(bus, opcode, address, bus->write_half_period);
    if (write_quad(bus, data, length)) return 1;
    gpio_put(bus->cs, true);
    return 0;
}

int32_t bmx_embedded_qspi_write(void *handle, uint32_t opcode, uint32_t address,
        const uint8_t *data, int32_t length, int32_t quad) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || length < 0 || length > bus->max_transfer ||
            (length && !data)) return 0;
    prefix(bus, opcode, address, bus->write_half_period);
    int result = 1;
    if (quad && length) result = write_quad(bus, data, length) && bmx_embedded_qspi_finish(bus);
    else for (int i = 0; i < length; ++i) write_byte(bus, data[i], bus->write_half_period);
    gpio_put(bus->cs, true);
    return result;
}

int32_t bmx_embedded_qspi_read(void *handle, uint32_t opcode, uint32_t address,
        uint8_t *data, int32_t length, int32_t dummy_clocks) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || !data || length <= 0 || length > bus->max_transfer ||
            dummy_clocks < 0 || dummy_clocks > 255) return 0;
    const uint32_t half_period = bus->read_half_period;
    prefix(bus, opcode, address, half_period);
    for (int i = 0; i < dummy_clocks; ++i) pulse(bus, half_period);
    for (int i = 0; i < length; ++i) {
        uint8_t value = 0;
        for (int bit = 0; bit < 8; ++bit) {
            busy_wait_at_least_cycles(half_period);
            gpio_put(bus->clock, true);
            busy_wait_at_least_cycles(half_period);
            value = (value << 1) | gpio_get(bus->data + 1);
            gpio_put(bus->clock, false);
        }
        data[i] = value;
    }
    gpio_put(bus->cs, true);
    return 1;
}

void bmx_embedded_qspi_close(void *handle) {
    bmx_qspi_t *bus = handle;
    if (!bus) return;
    if (bus->pending) bmx_embedded_qspi_finish(bus);
    pio_sm_set_enabled(bus->pio, bus->sm, false);
    dma_channel_unclaim(bus->dma);
    pio_remove_program(bus->pio, &bus->program, bus->offset);
    pio_sm_unclaim(bus->pio, bus->sm);
    gpio_deinit(bus->cs);
    gpio_deinit(bus->clock);
    for (uint i = 0; i < 4; ++i) gpio_deinit(bus->data + i);
    free(bus);
}
