/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <stdlib.h>
#include "rows.h"
#include "freertos/FreeRTOS.h"
#include "driver/gpio.h"
#include "driver/spi_master.h"
#include "esp_heap_caps.h"
#include "soc/soc_caps.h"

typedef struct {
    spi_host_device_t host;
    spi_device_handle_t device;
    spi_transaction_t transfer;
    uint8_t *packet, *shadow;
    int row_bytes, height, pending, valid;
} sharp_dma;

int sharp_dma_wait(sharp_dma *bus) {
    if (!bus->pending) return 1;
    spi_transaction_t *result = NULL;
    if (spi_device_get_trans_result(bus->device, &result, portMAX_DELAY) != ESP_OK) {
        bus->valid = 0;
        return 0;
    }
    bus->pending = 0;
    if (result == &bus->transfer) return 1;
    bus->valid = 0;
    return 0;
}

int sharp_dma_close(sharp_dma *bus) {
    if (!sharp_dma_wait(bus)) return 0;
    if (bus->device && spi_bus_remove_device(bus->device) != ESP_OK) return 0;
    bus->device = NULL;
    if (spi_bus_free(bus->host) != ESP_OK) return 0;
    heap_caps_free(bus->packet);
    free(bus->shadow);
    free(bus);
    return 1;
}

void *sharp_dma_open(int controller, int clk, int tx, int cs, int hz, int limit,
        int row_bytes, int height) {
    if (controller < 0 || controller >= SOC_SPI_PERIPH_NUM - 1 ||
        !GPIO_IS_VALID_OUTPUT_GPIO(clk) || !GPIO_IS_VALID_OUTPUT_GPIO(tx) ||
        !GPIO_IS_VALID_OUTPUT_GPIO(cs) || clk == tx || clk == cs || tx == cs ||
        hz <= 0 || hz > limit || hz > 2000000 || row_bytes <= 0 || row_bytes > 1020 ||
        height <= 0 || height > 255) return NULL;
    sharp_dma *bus = calloc(1, sizeof(*bus));
    if (!bus) return NULL;
    bus->host = controller + 1;
    bus->row_bytes = row_bytes;
    bus->height = height;
    int capacity = (row_bytes + 2) * height;
    spi_bus_config_t pins = {
        .mosi_io_num = tx, .miso_io_num = -1, .sclk_io_num = clk,
        .quadwp_io_num = -1, .quadhd_io_num = -1, .data4_io_num = -1,
        .data5_io_num = -1, .data6_io_num = -1, .data7_io_num = -1,
        .max_transfer_sz = capacity
    };
    if (spi_bus_initialize(bus->host, &pins, SPI_DMA_CH_AUTO) != ESP_OK) {
        free(bus);
        return NULL;
    }
    spi_device_interface_config_t config = {
        .command_bits = 8, .address_bits = 8, .clock_speed_hz = hz,
        .spics_io_num = cs, .flags = SPI_DEVICE_POSITIVE_CS | SPI_DEVICE_HALFDUPLEX,
        .queue_size = 1, .cs_ena_pretrans = (hz * 3 + 999999) / 1000000,
        .cs_ena_posttrans = (hz + 999999) / 1000000
    };
    int khz;
    if (spi_bus_add_device(bus->host, &config, &bus->device) != ESP_OK ||
        spi_device_get_actual_freq(bus->device, &khz) != ESP_OK || khz * 1000 > limit) {
        sharp_dma_close(bus);
        return NULL;
    }
    bus->packet = spi_bus_dma_memory_alloc(bus->host, capacity, MALLOC_CAP_INTERNAL);
    bus->shadow = malloc(row_bytes * height);
    if (!bus->packet || !bus->shadow) {
        sharp_dma_close(bus);
        return NULL;
    }
    return bus;
}

int sharp_dma_submit(sharp_dma *bus, const uint8_t *pixels, int stride,
        int top, int rows, const uint8_t *mask, int compare, int command, int vcom_due) {
    if (bus->pending) return -1;
    uint8_t first;
    int length = sharp_pack_rows(bus->packet, bus->shadow, bus->row_bytes, pixels,
        stride, top, rows, mask, compare && bus->valid, &first);
    if (!length && compare && !vcom_due) return 0;
    bus->transfer = (spi_transaction_t){
        .cmd = length ? command : (command & ~0x80), .addr = first,
        .length = length * 8, .tx_buffer = length ? bus->packet : NULL,
        .flags = SPI_TRANS_DMA_BUFFER_ALIGN_MANUAL
    };
    if (spi_device_queue_trans(bus->device, &bus->transfer, portMAX_DELAY) != ESP_OK) {
        bus->valid = 0;
        return -1;
    }
    bus->pending = 1;
    if (command & 0x20) bus->valid = 0;
    if (!top && rows == bus->height && !mask) bus->valid = 1;
    return length + 2;
}
