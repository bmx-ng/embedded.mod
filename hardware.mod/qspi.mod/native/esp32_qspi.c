/* Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <stdlib.h>
#include "freertos/FreeRTOS.h"
#include "driver/spi_master.h"
#include "driver/gpio.h"
#include "soc/soc_caps.h"

typedef struct {
    spi_transaction_t queued;
    bool pending;
    int32_t max_transfer;
    uint32_t write_override, read_override;
    spi_host_device_t host;
    spi_device_handle_t device;
} bmx_qspi_t;

void *bmx_embedded_qspi_create(int32_t controller, int32_t clock, int32_t io0,
        int32_t io1, int32_t io2, int32_t io3, int32_t cs, uint32_t frequency, int32_t max_transfer,
        uint32_t read_frequency) {
    if (controller < 0 || controller >= SOC_SPI_PERIPH_NUM - 1 ||
            max_transfer < 4092 || max_transfer > INT32_MAX / 8 - 4092 || !frequency || frequency > 80000000 ||
            !read_frequency || read_frequency > 80000000) return NULL;
    int pins[] = {clock, io0, io1, io2, io3, cs};
    for (int i = 0; i < 6; ++i) {
        if (!GPIO_IS_VALID_OUTPUT_GPIO(pins[i])) return NULL;
        for (int j = 0; j < i; ++j) if (pins[i] == pins[j]) return NULL;
    }
    bmx_qspi_t *bus = calloc(1, sizeof(*bus));
    if (!bus) return NULL;
    // IDF retains the last override. Select the direction on every split-clock transaction.
    if (frequency != read_frequency) {
        bus->write_override = frequency;
        bus->read_override = read_frequency;
    }
    bus->max_transfer = max_transfer;
    bus->host = (spi_host_device_t)(controller + 1);
    spi_bus_config_t config = {
        .sclk_io_num = clock, .data0_io_num = io0, .data1_io_num = io1,
        .data2_io_num = io2, .data3_io_num = io3,
        .data4_io_num = -1, .data5_io_num = -1, .data6_io_num = -1, .data7_io_num = -1,
        .max_transfer_sz = max_transfer,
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
    size_t max_bytes;
    if (spi_bus_get_max_transaction_len(bus->host, &max_bytes) != ESP_OK ||
            (size_t)max_transfer > max_bytes) {
        spi_bus_remove_device(bus->device);
        spi_bus_free(bus->host);
        free(bus);
        return NULL;
    }
    return bus;
}

static int32_t polling_write(void *handle, uint32_t opcode, uint32_t address,
        const void *data, int32_t length, uint32_t flags) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || length < 0 || length > bus->max_transfer ||
            (length && !data)) return 0;
    spi_transaction_t transaction = {
        .cmd = opcode, .addr = address, .length = (size_t)length * 8,
        .override_freq_hz = bus->write_override, .tx_buffer = data, .flags = flags,
    };
    return spi_device_polling_transmit(bus->device, &transaction) == ESP_OK;
}

int32_t bmx_embedded_qspi_write(void *handle, uint32_t opcode, uint32_t address,
        const void *data, int32_t length, int32_t quad) {
    return polling_write(handle, opcode, address, data, length, quad ? SPI_TRANS_MODE_QIO : 0);
}

int32_t bmx_embedded_qspi_write_direct(void *handle, uint32_t opcode, uint32_t address,
        const void *data, int32_t length) {
    return polling_write(handle, opcode, address, data, length,
        SPI_TRANS_MODE_QIO | SPI_TRANS_DMA_BUFFER_ALIGN_MANUAL);
}

int32_t bmx_embedded_qspi_read(void *handle, uint32_t opcode, uint32_t address,
        void *data, int32_t length, int32_t dummy_clocks) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || !data || length <= 0 || length > bus->max_transfer ||
            dummy_clocks < 0 || dummy_clocks > 255) return 0;
    spi_transaction_ext_t transaction = {
        .base = {.cmd = opcode, .addr = address, .rxlength = (size_t)length * 8,
            .override_freq_hz = bus->read_override, .rx_buffer = data, .flags = SPI_TRANS_VARIABLE_DUMMY},
        .dummy_bits = dummy_clocks,
    };
    return spi_device_polling_transmit(bus->device, &transaction.base) == ESP_OK;
}

int32_t bmx_embedded_qspi_begin_quad(void *handle, uint32_t opcode, uint32_t address,
        const void *data, int32_t length) {
    bmx_qspi_t *bus = handle;
    if (!bus || bus->pending || address > 0xffffff || !data ||
            length <= 0 || length > bus->max_transfer) return 0;
    bus->queued = (spi_transaction_t){
        .cmd = opcode, .addr = address, .length = (size_t)length * 8,
        .override_freq_hz = bus->write_override, .tx_buffer = data, .flags = SPI_TRANS_MODE_QIO | SPI_TRANS_DMA_BUFFER_ALIGN_MANUAL,
    };
    if (spi_device_queue_trans(bus->device, &bus->queued, portMAX_DELAY) != ESP_OK) return 0;
    bus->pending = true;
    return 1;
}

int32_t bmx_embedded_qspi_finish(void *handle) {
    bmx_qspi_t *bus = handle;
    if (!bus || !bus->pending) return 0;
    spi_transaction_t *completed = NULL;
    // An accepted descriptor must be retired before its storage can be reused.
    ESP_ERROR_CHECK(spi_device_get_trans_result(bus->device, &completed, portMAX_DELAY));
    bus->pending = false;
    return completed == &bus->queued;
}

void bmx_embedded_qspi_close(void *handle) {
    bmx_qspi_t *bus = handle;
    if (!bus) return;
    if (bus->pending) bmx_embedded_qspi_finish(bus);
    spi_bus_remove_device(bus->device);
    spi_bus_free(bus->host);
    free(bus);
}
