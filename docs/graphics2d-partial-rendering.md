# Partial rendering design

## Current architecture

`TDisplay.CreateBuffer()` allocates a full physical raster. `PresentPixels()`,
`PresentRegion()` and `PresentRegions()` read that raster from its origin and
finish using it before returning. Graphics2D keeps immediate-mode pixels in
the buffer and tracks up to eight dirty rectangles. Its view adapter maps
logical coordinates through orientation and nested views to physical pixels.
Embedded.UI retains widgets and can redraw clipped invalid rectangles, but
currently draws all of them into a full framebuffer before presenting.

The SPI/QSPI colour controllers have display RAM and can retain previously
flushed pixels. An RGB scanout controller instead needs continuously available
scanout storage, even if the CPU draws through a small buffer. Mono1 displays
often need controller-page aligned updates; a partial renderer must enlarge
the render area *before* drawing, rather than sending unrendered neighbouring
bits. `TDisplayBuffer` stores Mono1 as horizontal, MSB-first rows.

The display drivers and SPI/QSPI transport are in `embedded.mod`; the
`esp32.mod`, `pico.mod`, `nrf52.mod` and `esp8266.mod` repositories provide
platform peripherals. The ESP32 RGB driver owns scanout/buffer-exchange
behavior and must not claim region-local GRAM semantics without an explicit
copy into its scanout storage.

The portable SPI API currently exposes blocking writes. ESP32, nRF52 and
ESP8266 implement that entry point in target runtime code; Pico supplies its
SPI implementation in its platform module. The portable QSPI API is also
synchronous, although Pico's native implementation uses a PIO/DMA channel
internally and ESP32's bus is DMA-enabled. Neither API currently exposes a
completion token or a source-buffer lifetime contract for asynchronous
presentation. Dual draw buffers therefore depend on a later transport change.

## Tranche 1: region-local source contract

`PresentLocalRegion(buffer, x, y)` maps source pixel `(0, 0)` to physical
display pixel `(x, y)`. The buffer dimensions define the complete rectangle;
it must fit inside the display. `PresentLocalPixels()` carries the same contract
for external storage and an explicit row stride. A supporting driver advertises
`DisplayCapabilityLocalPresent`. Both calls are synchronous and release source
memory on return. Unsupported drivers return
`DisplayErrorUnsupportedOperation`; callers check the capability before
allocating a partial buffer. No existing full-raster method changes meaning.

ILI9341 and JD9853 share each driver's original transfer routine between
full-raster and region-local submissions. Source origin and destination window
are separate, including for padded row strides and panel RAM offsets. The
transfer staging arrays remain fixed-size. Additional GRAM drivers need the
same contract, including error paths and orientation tests, before a renderer
may use them. A caller should retain the full-buffer path when capability is
absent.

## Next tranches

1. Add a Graphics2D logical canvas independent of raster dimensions. Use a
   reusable, configurable strip or tile and a replayable render callback.
   Callbacks render only; application state updates once before replay. Clip
   every primitive, image, font and sprite to the tile after orientation and
   nested view transforms. Preserve direct full-buffer drawing.
2. Let UI perform layout/input/toast updates once, then replay the complete
   visible layer stack for each invalid tile. Keep its current full-buffer
   path and display-only module separation. Preserve damage on transfer error.
3. Add optional second buffer and asynchronous transport after specifying
   buffer ownership, DMA-accessible memory and alignment, GC roots, cache
   maintenance, completion, cancellation and error retry. Single-buffer
   synchronous operation remains the baseline.
4. Evaluate bounded retained commands, cost-aware dirty merging, proven
   opaque occlusion, caches, acceleration and visual improvements against
   measured device budgets. A command list needs full state snapshots,
   painter order, asset lifetime rules and explicit capacity failure.

## Verification and measurement

Use a mock display to assemble local submissions and compare every pixel with
the full-buffer path. Cover edge tiles, padded strides, orientation, nested
views, Mono1 page expansion, transparent/overlapping sprites, text, shapes,
old and new damage, overlays and transfer failure retry. Compile display-only
and interactive UI separately. Build and, where hardware is identified, run
representative ILI9341/JD9853 and other SPI/QSPI panels on Pico/Pico2,
ESP32, nRF52 and ESP8266. RGB scanout needs a separate regression path.

Keep existing benchmark workloads and checksums. Add equivalent full,
single-partial and dual-partial workloads at 1/2, 1/4, 1/10 and 1/20 screen
buffers. Record managed/native peak RAM (including staging and scanout),
raster/transfer/wait/total time, bytes, rendered pixels, allocations and
input latency. Compare LVGL on identical hardware and visual workload where
practical, reporting image quality separately from throughput. LVGL's
[v8 display interface](https://docs.lvgl.io/8/_downloads/39cea4971f327964c804e4e6bc96bfb4/LVGL.pdf)
and [v8.3 reference](https://docs.lvgl.io/8.3/_downloads/39cea4971f327964c804e4e6bc96bfb4/LVGL.pdf)
motivate small replayable draw buffers and explicit flush completion, but do
not determine this API or its resource budgets.
The current [LVGL display setup](https://lvgl.io/docs/open/9.5/main-modules/display/setup.html)
and [display API](https://github.com/lvgl/lvgl/blob/master/include/lvgl/display/lv_display.h)
still distinguish partial rendering from full/direct modes and require an
explicit flush-ready signal before a draw buffer can be reused.
