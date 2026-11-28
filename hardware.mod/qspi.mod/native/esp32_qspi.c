/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <stdlib.h>
#include "driver/spi_master.h"
#include "driver/gpio.h"
#include "soc/soc_caps.h"

typedef struct {
    spi_host_device_t host;
    spi_device_handle_t device;
} bmx_qspi_t;

void *bmx_embedded_qspi_create(int32_t controller, int32_t clock, int32_t io0,
        int32_t io1, int32_t io2, int32_t io3, int32_t cs, uint32_t frequency) {
    if (controller < 0 || controller >= SOC_SPI_PERIPH_NUM - 1 ||
            !frequency || frequency > 80000000) return NULL;
    int pins[] = {clock, io0, io1, io2, io3, cs};
    for (int i = 0; i < 6; ++i) {
        if (!GPIO_IS_VALID_OUTPUT_GPIO(pins[i])) return NULL;
        for (int j = 0; j < i; ++j) if (pins[i] == pins[j]) return NULL;
    }
    bmx_qspi_t *bus = calloc(1, sizeof(*bus));
    if (!bus) return NULL;
    bus->host = (spi_host_device_t)(controller + 1);
    spi_bus_config_t config = {
        .sclk_io_num = clock, .data0_io_num = io0, .data1_io_num = io1,
        .data2_io_num = io2, .data3_io_num = io3,
        .data4_io_num = -1, .data5_io_num = -1, .data6_io_num = -1, .data7_io_num = -1,
        .max_transfer_sz = 4092,
        .flags = SPICOMMON_BUSFLAG_QUAD,
    };
    if (spi_bus_initialize(bus->host, &config, SPI_DMA_CH_AUTO) != ESP_OK) {
        free(bus);
        return NULL;
    }
    spi_device_interface_config_t device_config = {
        .command_bits = 8, .address_bits = 24,
        .clock_speed_hz = (int)frequency, .mode = 0, .spics_io_num = cs,
        .flags = SPI_DEVICE_HALFDUPLEX, .queue_size = 1,
    };
    if (spi_bus_add_device(bus->host, &device_config, &bus->device) != ESP_OK) {
        spi_bus_free(bus->host);
        free(bus);
        return NULL;
    }
    return bus;
}

int32_t bmx_embedded_qspi_write(void *handle, uint32_t opcode, uint32_t address,
        const void *data, int32_t length, int32_t quad) {
    bmx_qspi_t *bus = handle;
    if (!bus || address > 0xffffff || length < 0 || length > 4092 ||
            (length && !data)) return 0;
    spi_transaction_t transaction = {
        .cmd = opcode, .addr = address, .length = (size_t)length * 8,
        .tx_buffer = data, .flags = quad ? SPI_TRANS_MODE_QIO : 0,
    };
    return spi_device_polling_transmit(bus->device, &transaction) == ESP_OK;
}

int32_t bmx_embedded_qspi_read(void *handle, uint32_t opcode, uint32_t address,
        void *data, int32_t length, int32_t dummy_clocks) {
    bmx_qspi_t *bus = handle;
    if (!bus || address > 0xffffff || !data || length <= 0 || length > 4092 ||
            dummy_clocks < 0 || dummy_clocks > 255) return 0;
    spi_transaction_ext_t transaction = {
        .base = {.cmd = opcode, .addr = address, .rxlength = (size_t)length * 8,
            .rx_buffer = data, .flags = SPI_TRANS_VARIABLE_DUMMY},
        .dummy_bits = dummy_clocks,
    };
    return spi_device_polling_transmit(bus->device, &transaction.base) == ESP_OK;
}

void bmx_embedded_qspi_close(void *handle) {
    bmx_qspi_t *bus = handle;
    if (!bus) return;
    spi_bus_remove_device(bus->device);
    spi_bus_free(bus->host);
    free(bus);
}
