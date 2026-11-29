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

## Single strip replay and retained UI

Construct a TPartial2DRenderer with a physical row count. Its managed pixel
storage is the display's minimum row stride times that count. BufferBytes()
reports this storage, excluding the context, driver staging and panel memory.
PresentRegion() accepts root screen coordinates in the display orientation.
The callback receives the logical bounds intersecting each physical strip and
starts with zeroed scratch storage. Draw the background and scene in painter
order. All callbacks for a frame must see the same application state. Balance
views and saved states, and use the supplied context for drawing only.

For a retained UI the constructor and frame loop are:

```blitzmax
Import Embedded.UI.Partial
Local ui:TUIContext = TPartialUIContext.CreatePartial(display, 16)
If Not ui Then RuntimeError "Partial presentation unavailable"
ui.Root().Label("Ready")
Local result:Int = ui.Present()
```

Present() advances input and timers once, lays out the scene, then paints and
submits its damage. A transfer error retains all damage for retry. Render()
alone returns False on a partial context because it has no persistent frame.
The public frame adapter has no addressable full-screen pixel storage.
RGB565 at 240 by 320 with 16 rows uses 7,680 bytes of draw storage.

Run `python3 tests/run_partial_host.py` with the desktop BlitzMax SDK to
compare assembled strips against full raster output under all four
orientations. The same fixture can be built directly for embedded targets.

## Two buffers and Pico ST77916 QSPI

Pass 2 as the buffer count to TPartial2DRenderer.Create(), or as the fourth
argument to TPartialUIContext.CreatePartial(). Creation requires both local
and queued-local presentation capabilities. Each buffer holds the configured
row count. While one submission is outstanding the application thread draws
the next strip, then waits for completion before submitting it. PresentRegion()
drains the final transfer before returning. A failed wait releases the source
and propagates the error to the caller. Cancel between region calls, or drain
the outstanding transfer with FinishLocalRegion() when using the driver API
directly. Use a single owner for rendering, presentation and bus operations.

ST77916 converts RGB565 into its existing 4,092-byte wire buffer, splitting
large strips at whole rows. On Pico only the final chunk of each submission
runs asynchronously. For a 360-pixel row this is at most five rows. The bus
retains the wire array during DMA and drains DMA and the PIO shifter before
releasing chip select. Close waits for any outstanding write. Pico has no
data cache on this SRAM path. ESP32 currently uses synchronous QSPI.

## Retained rectangle and sprite commands

Import Embedded.Graphics2D.Commands and construct TEmbeddedDrawList with a
fixed command capacity. AddRect() records an opaque solid in root logical
coordinates. AddSprite() records a sheet, frame index, handle location, tint,
flip flags, opacity and key. Check each append result before presenting the
list. A failed append preserves all previous entries. Clear() drops retained
sheet references and reuses the same slots. Callers retain any external image
bytes for as long as the list refers to them. Use the ordinary replay callback
for arbitrary drawing state, nested views, text and custom primitives.

DrawScene() skips entries outside the current strip and begins at the last
opaque rectangle which covers the entire requested area. Sprites never count
as opaque cover. Remaining commands execute in insertion order.

## Dirty region costs and acceleration

SetRegionSetupCost() accepts a UI-specific estimate of window setup cost in
pixels. The merge costs one enclosing rectangle and one setup. Keeping two
rectangles costs the sum of their areas and two setups. The default negative
setting keeps the established adjacency policy. The bounded list still falls
back to full damage on overflow. Use the panel benchmark to calibrate a board
before changing its default.

The existing ESP32 RGB PPA backend already registers optional RGB565 fills
and blits with the portable raster. Translated strip fills pass the actual
strip dimensions and stride to the ordinary raster. Full-canvas image pointers
cannot represent a strip; images currently use the pixel-access fallback.
The ESP32 blit backend itself declines opacity, scaling and RGB888 conversion
where hardware rounding would change pixels. Profile actual scenes before
adding caches or another accelerator interface. Coverage fonts would require
a new font asset encoding and blending path; masks and multi-layer shadows
would also need separate memory budgets. Keep those as independent feature
decisions once panel timing and available RAM are known.

AddGradient() records an opaque vertical gradient in the same command slot as
a solid rectangle. It computes each visible row from its absolute offset
within the original gradient. The endpoints and interpolation therefore agree
across strip boundaries, and the renderer needs no gradient image or cache.

## Monochrome page alignment

The SSD1306 local presenter requires rectangles starting on an eight-row
physical page boundary and ending on a page boundary or at the visible
bottom edge. LocalRowAlignment() exposes this requirement before allocation.
Choose a multiple of eight rows (or the entire display height). The scheduler
expands damage in physical coordinates, converts the enlarged area back to
logical coordinates and requests all neighbouring pixels from the scene.
Mono1 sources remain horizontal MSB-first rows. Only the driver converts
them to vertical page bytes. Full-raster calls retain their original behavior.
