# Partial rendering design

## Full-buffer architecture

`TDisplay.CreateBuffer()` allocates a full physical raster. `PresentPixels()`,
`PresentRegion()` and `PresentRegions()` read that raster from its origin and
finish using it before returning. Graphics2D keeps immediate-mode pixels in
the buffer and tracks up to eight dirty rectangles. Its view adapter maps
logical coordinates through orientation and nested views to physical pixels.
Embedded.UI retains widgets and can redraw clipped invalid rectangles, but
the full-buffer context draws all of them into a full framebuffer before presenting.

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

At the start of this work the portable SPI API exposed blocking writes. ESP32, nRF52 and
ESP8266 implement that entry point in target runtime code; Pico supplies its
SPI implementation in its platform module. The original portable QSPI API was
synchronous, although Pico's native implementation uses a PIO/DMA channel
internally and ESP32's bus is DMA-enabled. Neither original API exposed a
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

## Original implementation sequence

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

For a scene with a uniform backdrop, initialise each strip to that colour
and draw the foreground in the callback:

```blitzmax
Local result:Int = renderer.PresentRegionOnColor(scene, x, y, width, height, $102030)
```

The colour also covers any extra pixels required by row or page alignment.
Reconstruct foreground content across the bounds supplied to the callback.
Ordinary `PresentRegion()` starts with zero-filled strips.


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

In staged mode ST77916 packs RGB565 into a reusable wire buffer sized
from the bus transfer limit. The default 4,092 bytes fit five 360-pixel
rows. Setting QSPIOpen()'s maxTransferBytes to 25,920 fits an entire
36-row strip. Only the final chunk of a queued submission overlaps the
next draw. On Pico each quad payload uses one byte-wide DMA transfer
feeding PIO. The bus retains the array and waits for both DMA and the PIO
shifter before releasing chip select. Close drains an outstanding write.
ESP32 also supports queued quad writes. Direct RGB565BE mode is a separate
display option which removes the staging array.

## Retained drawing commands

Import Embedded.Graphics2D.Commands and construct TEmbeddedDrawList with a
fixed command capacity. AddRect() records an opaque solid in root logical
coordinates. AddSprite() records a sheet, frame index, handle location, tint,
flip flags, opacity and key. Check each append result before presenting the
list. A failed append preserves all previous entries. Clear() drops retained
sheet, font and string references and reuses the same slots. Callers keep
externally backed font and image bytes valid until the list is cleared.

AddText(), AddLine() and AddArc() accept a recording context followed by the
ordinary drawing arguments. They capture colour, origin, composed quarter-turn
view and effective viewport at append time. Text also retains its font, string
and scale. The recording context can come from renderer.Graphics() and does
not require a separate full framebuffer. Finish any views before presenting.

```blitzmax
Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(4)
Local g:TEmbedded2DContext = renderer.Graphics()
g.SetFont(Spleen5x8Font())
g.SetColorValue($20d090)
If Not list.AddRect(0, 0, g.Width(), g.Height(), $172437) Then RuntimeError "Background capacity"
If Not list.AddArc(g, 32, 32, 26, 145, 178, 3) Then RuntimeError "Arc capacity"
g.SetColorValue($ffffff)
If Not list.AddLine(g, 32, 32, 50, 15) Then RuntimeError "Needle capacity"
If Not list.AddText(g, "72 kPa", 18, 38) Then RuntimeError "Label capacity"
Local result:Int = renderer.PresentRegion(list, 0, 0, g.Width(), g.Height())
```

Replay on a root context at drawing rotation zero with one free view-stack
slot. The list collapses nested recording views into one replay view per
stateful primitive. The strip renderer preserves the original logical clip
and limits writes through the backing strip. This keeps diagonal lines on
the same pixels when damage crosses the middle of the line. Bounds cull
commands outside a strip. An opaque rectangle or gradient covering the
whole requested area permits replay to start at that command.

### Culling covered commands

For a reusable list that paints opaque panels over other content, pass a
second capacity to `Create()`. For example, a 15-command list with a budget
of two can check up to two later solid rectangles per command:

```blitzmax
Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(15, 2)
' Record the scene and its overlays in ordinary painter order.
Local replayCount:Int = list.PrepareReplay()
```

The preparation pass visits commands backwards. A command is omitted if a
single later solid rectangle contains its entire conservative footprint.
The replay table keeps the remaining commands in their original order.
When the cover budget fills, a newly encountered solid rectangle replaces
the oldest one inspected. A small budget can miss an opportunity and draw
extra pixels. Partial overlap keeps the earlier command. Gradients, text,
arcs and sprites can be hidden by a solid fill. They do not establish solid
coverage for this pass.

`Count()` reports the recorded command count. `PrepareReplay()` reports the
count after this whole-list pass, before the per-strip intersection checks.
Preparation is optional: the first replay after appending or clearing builds
the table if needed. Reuse the prepared list across damage rectangles,
strips and frames. A failed append leaves the prepared table valid.

The zero-budget default uses the original command array. A positive budget
reserves one reference per command slot and one per cover slot, plus array
headers. Preparation and replay allocate nothing. Preparation takes at most
command count × cover capacity containment checks. A list rebuilt each frame
must recover that cost from the commands it skips.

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


## Replaying immediate drawing

```blitzmax
Import Embedded.Graphics2D.Partial

Type TScreen Implements IEmbedded2DScene
	Field position:Int

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		g.SetClsColorValue($102030)
		g.Cls()
		g.SetColorValue($ffffff)
		g.FillCircle(position, 40, 10)
	End Method
End Type
```

After initializing a supported display, create the renderer once and update
the scene once per frame. A failed submission may have updated part of the
display. Resubmit the same damage with the same scene state to repair it.

```blitzmax
Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(display, 16)
If Not renderer Then RuntimeError "Partial presentation unavailable"
Local scene:TScreen = New TScreen
scene.position = 48
Local result:Int = renderer.PresentRegion(scene, 0, 0, display.LogicalWidth(), display.LogicalHeight())
```

## Validation status

The host equivalence fixture runs with portable BlitzMax modules and native
software raster routines. It compares every assembled pixel against a full
raster across four orientations, single and delayed-read dual buffers, Mono1
and RGB565, odd dimensions, aligned page expansion, nested drawing, sprites,
gradients, UI overlays and retry. Host tests do not exercise GPIO or DMA.
The firmware fixture builds for pico, pico2_w, esp32s3_n16r8,
promicro_nrf52840 and d1_mini_esp12f. The combined ST77916, ILI9341, JD9853
and SSD1306 driver import check and the panel benchmark build for pico2_w.

The graphics benchmark results include physical ST77916 readbacks and
single/dual strip timings on the Pico 2 W and Baguette S3. RP2040 still
requires a physical panel run. See the [benchmark records](../benchmarks/graphics2d/README.md)
for the tested settings and scope of each check.

### Reusing a fixed byte budget for narrow damage

`TPartial2DRenderer.CreateWithWorkspace(display, pixels, bytes)` accepts
caller-owned writable memory and performs synchronous local transfers. Keep
the allocation valid for the renderer's lifetime. Supply enough bytes for a
full physical row, or one complete row-alignment unit when the display requires
one. The renderer first expands damage for the device's full-row or page
requirements. It then packs rows at the resulting physical width and uses
the available bytes to cover as many aligned rows as fit. A wider subsequent
update reuses the same allocation. The scene receives ordinary logical
coordinates and may be replayed several times.

On an 800×480 RGB565 panel a 38,400-byte workspace holds 24 full-width rows.
A narrower gauge update fits in fewer, taller tiles, reducing repeated widget
and geometry work without increasing the SRAM budget. Use CreateWithBuffer
when the application needs a fixed pitch and strip height.
