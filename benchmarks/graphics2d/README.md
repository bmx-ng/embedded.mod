# Graphics2D benchmarks

This directory contains deterministic, allocation-free timed workloads for the
portable embedded Graphics2D renderer. The first benchmark deliberately draws
only to memory. It measures raster performance without mixing in SPI bandwidth,
DMA, VSync, or display-controller setup time.

`graphics2d_render_benchmark.bmx` runs the same suite against 160x128 RGB565 and
Mono1 buffers. It covers full and small fills, horizontal and diagonal lines,
rectangle and circle primitives, unscaled and scale-3 bitmap text, RGB565
copies, scaling, tinting, alpha blending, rounded-rectangle outlines and fills,
arcs, and a rotated drawing target.

Each workload is warmed twice and measured seven times. Output uses stable
comma-separated `key=value` records beginning with `G2D_BENCH`. Sample rows
preserve timing variation; summary rows provide the best and arithmetic mean.
The best time is useful for comparing raster changes because it is least
affected by interrupts. Every sample also checksums the complete framebuffer.
The run fails if identical workloads produce different pixels.

Build a release firmware in the usual way, for example:

```sh
bmk makeapp -r -a -board pico2 benchmarks/graphics2d/graphics2d_render_benchmark.bmx
bmk makeapp -r -a -board baguette_s3 benchmarks/graphics2d/graphics2d_render_benchmark.bmx
```

Graphics workloads may use a larger managed heap. On a PSRAM-equipped ESP32,
for example:

```sh
bmk makeapp -r -a -board esp32_s31_korvo_1 -heap-region psram -heap 512k \
    benchmarks/graphics2d/graphics2d_render_benchmark.bmx
```

Capture the serial output before and after a renderer change, then compare it:

```sh
python3 benchmarks/graphics2d/compare_results.py before.log after.log
```

The comparison reports `old / new` speedup and elapsed-time percentage change.
A positive speedup above `1.00x`, or a negative percentage, is an improvement.

## Sprite workloads

`graphics2d_sprite_benchmark.bmx` isolates the sprite layer from the broader
primitive suite. It measures opaque, flipped, tinted and translucent atlas
frames; the same operations with a one-bit transparency mask; animation-frame
selection; player advancement; animated drawing; and 24-sprite scenes. It also
measures filling and submitting a reusable `TEmbeddedSpriteBatch`, compares the
submission with an equivalent manual scene, and records old/new sprite damage
tracking independently from raster work. The timed sections allocate no memory
and use stable `G2D_SPRITE_BENCH` records.

The benchmark runs against both RGB565 and Mono1 memory targets. Build it with
the same board, compiler, CPU frequency and heap options before and after a
sprite change, for example:

```sh
bmk makeapp -r -a -board esp32_s31_korvo_1 -heap-region psram -heap 512k -x \
    benchmarks/graphics2d/graphics2d_sprite_benchmark.bmx
```

Frame lookup and player cases fold their numerical result into the checksum as
well as checking the framebuffer, so an apparently faster timing cannot hide a
playback-semantics change.

Sprite sheets expose logical `FrameBounds`, `InvalidateFrame`, and
`InvalidateTransition` operations. These use the complete untrimmed frame
canvas, so moving a trimmed atlas frame cannot leave stale edge pixels behind.
Invalidation changes no pixels: the application remains responsible for
restoring the previous background before drawing the new sprite. Fixed-capacity
sprite batches retain painter-order commands and reuse all command storage
after construction.

The initial S31 captures in `results` provide the first sprite reference. A
packed-channel lookup table for opaque masked tinting preserves identical
output while reducing 512 tinted 16x16 draws from 47,131 us to 38,785 us
(17.7%).

The S31 sprite-batch capture shows 64 submissions of 24 static masked sprites
falling from 128,499 us through ordinary sheet calls to 81,423 us through a
prepared batch (36.6%). Both cases produce checksum `2036932855`; the batch
caches validated source and destination rectangles but traverses exactly the
same pixels. Preparing all 24 commands takes about 152 us per preparation, so
longer-lived batches provide the greatest benefit.

## Benchmark rules

- Use release builds; debug builds measure checking and instrumentation.
- Keep the board, CPU frequency, compiler and build options unchanged.
- Do not compare results with different `format` values.
- Preserve workload iteration counts when creating an optimisation baseline.
- Rendering and physical presentation must remain separate measurements.
- Add a new workload rather than changing an existing workload's meaning.

Physical presentation benchmarks will use this core with an initialized display
and driver-owned framebuffer. Create the benchmark with `CreateWithBuffer`, then
call `RunPresentationSuite(display)`. It measures complete, half-size, 32x32,
and two-region updates. Those results use `phase=present` so SPI or parallel-
transfer improvements cannot be mistaken for raster improvements. A hardware
launcher is intentionally responsible for pins, bus rate and display setup,
which must be recorded alongside its captured results.

The ESP32-S31 Korvo-1 800x480 RGB launcher is provided as a reference physical
adapter:

```sh
bmk makeapp -r -a -board esp32_s31_korvo_1 -heap-region psram -heap 512k -x \
    benchmarks/graphics2d/graphics2d_present_esp32_s31_korvo_1.bmx
```

## Representative UI frames

`graphics2d_ui_frame_esp32_s31_korvo_1.bmx` measures a deterministic retained
dashboard built from `Embedded.UI`. It exercises real layout, labels, status
indicators, an arc gauge, a sparkline, and a progress bar. The three cases are:

- `single_status`: one small status indicator changes;
- `dashboard_tick`: several separated dashboard values change together;
- `full_redraw`: the complete retained tree is redrawn.
- `arc_gauge`, `sparkline`, and `progress_bar`: one dashboard widget changes in
  isolation, making remaining widget-level rendering costs visible.
- `arc_gauge_no_ticks`, `arc_gauge_no_text`, `arc_gauge_arcs_only`, and
  `arc_gauge_thin_arc_only`: progressively remove gauge decoration and arc
  width so track/value raster cost can be separated from text and ticks.

Each case reports four separate phases. `ui_prepare` measures widget state
updates and invalid-region merging, `ui_render` measures retained-tree drawing,
`ui_present` measures physical display submission, and `ui_frame` is their sum.
The records also include the mean dirty-region count and pixel area, making it
possible to distinguish drawing improvements from better damage tracking or
display-driver behaviour.

Run the S31 reference workload with:

```sh
bmk makeapp -r -a -board esp32_s31_korvo_1 -heap-region psram -heap 512k -x \
    benchmarks/graphics2d/graphics2d_ui_frame_esp32_s31_korvo_1.bmx
```

This is intentionally a display-only scene. It does not import touch or the
interactive control adapter, so input polling cannot distort the frame timings.

The checked-in `results` directory contains matching S31 baseline and optimized
captures. The optimized renderer temporarily disables primitive-level damage
tracking while a retained UI region is drawn, then publishes the UI's already
merged regions once. Compare the captures with:

```sh
python3 benchmarks/graphics2d/compare_results.py \
    benchmarks/graphics2d/results/esp32_s31_korvo_1_2026-11-15_ui_frame.log \
    benchmarks/graphics2d/results/esp32_s31_korvo_1_2026-11-15_ui_frame_optimized.log
```

On the reference device this reduces best dashboard render time from 56,075 us
to 47,290 us (15.7%) and full-redraw render time from 69,544 us to 51,473 us
(26.0%). Physical presentation is synchronized to the display and can therefore
move between refresh boundaries even when drawing becomes faster; use
`ui_render` when evaluating renderer-only changes.

The scaled-text captures add `text_spleen_5x8_scale3` to the raster suite. On
the S31, emitting enlarged RGB565 mask rows as horizontal runs reduces this
case from 23,523 us to 21,084 us (10.4%) without changing unscaled RGB565 or
Mono1 output. In the representative dashboard capture, the same change reduces
best dashboard rendering from 47,290 us to 45,670 us (3.4%) and full redraw
rendering from 51,473 us to 49,556 us (3.7%).

The isolated-widget profile records the cost of the same dashboard components
without changing their normal retained rendering. Its S31 baseline identifies
the arc gauge as the dominant widget at 22,165 us, compared with 7,040 us for
the sparkline and 4,354 us for the progress bar.

The native-arc capture moves complete clipped arc rasterization behind one
Graphics2D call while preserving the transformed fallback. On the S31 this
reduces isolated arc-gauge rendering from 22,165 us to 15,906 us (28.2%), the
multi-widget dashboard from 46,153 us to 37,285 us (19.2%), and full redraw
rendering from 49,788 us to 40,502 us (18.7%).

The component breakdown then removes ticks, text, and arc thickness in stages.
It shows that ticks are negligible, text contributes about 1.4 ms, and the two
eight-pixel arc bands account for roughly 10.7 ms beyond the thin-arc control.

Reusing each segment's sine and cosine across all thickness rings preserves the
same geometry while reducing the full gauge from 16,121 us to 7,643 us (52.6%).
The representative dashboard falls from 38,371 us to 25,196 us (34.3%), and a
full retained redraw from 40,619 us to 27,323 us (32.7%). The one-pixel control
case remains effectively unchanged, confirming that the gain comes from
eliminating repeated thick-arc angle calculations.

The batched-polyline capture reuses the sparkline's coordinate storage and
submits all connected segments through one native raster call. Isolated
sparkline rendering falls from 7,289 us to 6,638 us (8.9%), and the dashboard
update containing it falls from 25,196 us to 23,784 us (5.6%). Full redraw is
effectively unchanged at 1.1%, as expected: the optimization removes repeated
language/native boundary work rather than reducing the number of line pixels.

Selecting the clipped RGB565 pixel writer once per segment then removes the
generic format dispatch from every line pixel. Against the batched-polyline
capture, this reduces the sparkline from 6,638 us to 6,275 us (5.5%), the
dashboard from 23,784 us to 22,995 us (3.3%), and full redraw from 27,023 us to
26,064 us (3.5%). Thick arc cases also improve by roughly 4--5% because they
share the same clipped line rasterizer.

Native clipped rounded rectangles preserve the PPA-eligible rectangular centre
while moving corner construction behind one Graphics2D call. The isolated
progress bar remains effectively unchanged (3,508 us versus 3,536 us), showing
that its large centre was already efficient. The broader dashboard improves
from 22,995 us to 21,899 us (4.8%), and full redraw from 26,064 us to 25,333 us
(2.8%), due to the other rounded retained surfaces. The raster suite includes
dedicated outline and fill cases so corner and centre costs remain visible.
The initial S31 reference records 96 RGB565 outlines in 2,848 us and 48 fills
in 2,265 us; their Mono1 equivalents take 236 us and 143 us respectively at
the format-adjusted iteration counts.

### ST77916 strip comparison

Build `partial_st77916_pico.bmx` for Pico 2 W with the HD18004C18 panel and
the QSPI wiring used in the ST77916 bring-up example. Each row reports twelve
identical scene updates, first with a full raster, then with single and dual
buffers at half, quarter, tenth and twentieth screen sizes. The draw-byte count
excludes the shared 4,092-byte driver staging array. Payload bytes exclude
window commands. Scene time covers callback execution. Total time includes
all final waits, so subtracting scene time does not measure bus occupancy.
Arena allocations are sampled before formatting the output.
The submit timer covers synchronous writes and queue submission, including
wire conversion. The wait timer covers explicit queued completion calls.
Arena high water is cumulative since boot across all configurations.

### Baguette S3 and ST77916

Use `partial_st77916_baguette_s3.bmx` with the Baguette QSPI diagnostic
wiring at 4 MHz. The Graphics2D workload matches the Pico strip comparison.
The retained UI first paints its label and progress bar, then times twelve
bar updates from 8 to 96. It runs twice per size, once with the full screen
invalidated and once with just widget damage. Initial setup and the first UI
paint are outside the timer. Rows report cumulative times in microseconds
and submitted RGB565 payload bytes. This size sweep uses synchronous writes.

Build the strip sweep with a 132 KiB managed heap. It reserves 129,600 bytes
of static SRAM for pixels and presents 180-, 90-, 36- and 18-row views of
that storage in one boot. The bytes reported per configuration are its usable
draw-buffer size. The reserved pixel memory stays constant for that sweep.
For the 360-row full-raster baseline build `full_st77916_baguette_s3.bmx`
with a 40 KiB managed heap. It reserves a separate 259,200-byte static
framebuffer and exercises the original full-raster APIs.

On the Baguette S3, mean elapsed time per update over twelve frames was as
follows. One full-buffer run and one strip sweep were recorded.
[Raw device measurements](results/baguette_s3_st77916_2026-11-29.log).

| Buffer rows | Usable draw bytes | Graphics2D redraw (ms) | Full UI redraw (ms) | Progress bar damage (ms) |
| ---: | ---: | ---: | ---: | ---: |
| 360 | 259,200 | 222.9 | 223.7 | 15.3 |
| 180 | 129,600 | 224.9 | 226.0 | 16.0 |
| 90 | 64,800 | 225.7 | 226.6 | 15.9 |
| 36 | 25,920 | 229.0 | 230.4 | 15.8 |
| 18 | 12,960 | 232.6 | 234.3 | 16.9 |

The 36-row buffer used 10% of the full raster's draw storage. A complete UI
redraw took about 3% longer. Updating only the bar sent 16,128 bytes per
frame (6.2% of a full screen) for every size. The 36-row renderer submitted
the bar in one transfer region and the 18-row renderer needed two. All timed
loops recorded zero managed arena allocations. The timing includes synchronous
presentation and wire conversion. Input latency and peak total device RAM were
outside the scope of this run.

### Baguette S3 queued DMA at 36 rows

Build `async_st77916_baguette_s3.bmx` for `baguette_s3` with `-heap 204k`.
It runs the same twelve Graphics2D scene updates, full UI redraws and
progress-bar-only updates above. All four configurations run in one boot at
4 MHz with managed internal SRAM strips. A single strip uses polling DMA.
Two strips use interrupt-driven DMA and wait for the final transfer before
returning from each presentation. No rendering thread is needed.

| Draw buffers | Wire staging bytes | Draw + staging bytes | Graphics2D (ms/frame) | Full UI (ms/frame) | Progress bar (ms/frame) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4,092 | 30,012 | 228.74 | 229.68 | 15.75 |
| 2 | 4,092 | 55,932 | 228.61 | 228.72 | 15.96 |
| 1 | 25,920 | 51,840 | 218.98 | 220.10 | 15.40 |
| 2 | 25,920 | 77,760 | 212.77 | 214.86 | 15.53 |

The default 4,092-byte wire buffer fits five complete 360-pixel rows. For
36 rows the driver sends seven five-row chunks synchronously and can overlap
only the last row with rendering. Passing 25,920 as the last argument to
`QSPIOpen()` lets the ST77916 driver stage and submit the entire strip at
once. A draw buffer holds native RGB565, and the separate staging buffer
holds pixels in wire byte order. The byte totals above cover these buffers
only. Driver state, DMA descriptors, arena overhead and UI objects are extra.

With full-strip staging, queuing saved about 6 ms per Graphics2D redraw and
5 ms per full UI redraw over polling with the same staging size. Each bar
update fits in one strip and drains before returning, leaving no next strip
to render while it transfers. All timed loops recorded zero managed arena
allocations. Native allocation counts and input latency were unmeasured.

After each workload, the board sampled 1,360 panel pixels, including both
sides of strip boundaries. Hashes matched the synchronous baseline for all
four configurations. Each case also checked a known red pixel written with
queued DMA, conflicting operations during a pending write, single completion,
and close with a transfer pending. Readback, collection between workloads
and queue checks were outside the timings.
[Raw board results](results/baguette_s3_st77916_dma_2026-11-29.log).

### Baguette S3 clock sweep

The [clock sweep results](results/baguette_s3_st77916_clock_2026-11-29.md)
compare one and two 36-row draw buffers at eleven requested QSPI clocks with
both wire staging sizes. Each workload has two panel readbacks. A separate
RGB565 pattern test checks every pixel and distinguishes fast-write integrity
from same-speed readback on this wiring.

### Baguette S3 with independent read and write clocks

Pass the optional read frequency after the maximum transfer size in
`QSPIOpen()`. Omitting it or passing zero uses the write frequency for both
directions. This Baguette configuration stages one full 36-row RGB565 strip:

```blitzmax
Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, 40000000, 25920, 4000000)
```

Build `split_clock_st77916_baguette_s3.bmx` for `baguette_s3` with a 204 KiB
managed heap. It opens the bus once per staging size. All window commands,
synchronous pixel writes and queued DMA writes use the 40 MHz setting. The
command, dummy clocks and data of each read use the 4 MHz setting.

Mean milliseconds per update across twelve frames, including the final wait:

| Wire staging bytes | 36-row draw buffers | Graphics2D | Full UI | Progress bar only |
| ---: | ---: | ---: | ---: | ---: |
| 4,092 | 1 | 109.99 | 110.60 | 8.29 |
| 4,092 | 2 | 110.88 | 111.79 | 8.58 |
| 25,920 | 1 | 102.04 | 102.81 | 8.03 |
| 25,920 | 2 | 95.40 | 97.90 | 8.28 |

All twelve workload samples matched the previous 4 MHz readback hashes.
Three full-screen patterns per staging size also matched every expected
RGB565 value (777,600 pixel comparisons). Pattern and workload readbacks ran
outside the timers on the same open connection as their writes. All timed
loops recorded zero managed arena allocations.
[Raw board measurements](results/baguette_s3_st77916_split_clock_2026-11-29.log).

The [RGB565 staging profile](results/baguette_s3_st77916_rgb565_staging_2026-11-29.md) compares the original byte loop and native word copy on these same workloads.

### Direct wire-order DMA on the Baguette S3

Pass `True` as the fourth argument to `TST77916Display.Create()` to select
`DisplayPixelFormatRGB565BE`. Both Graphics2D and retained UI still take
ordinary RGB colors. The raster stores the most significant byte first, and
the panel sends those bytes directly. The default driver uses native-order
RGB565 and the staged transfer path.

```blitzmax
Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, 40000000, 25920, 4000000)
Local panel:TST77916Display = TST77916Display.Create(bus, TST77916Config.HD18004C18(), 18, True)
If Not panel Or Not panel.Initialize() Then RuntimeError "Display initialization failed"
Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(panel, 36, 2)
```

Use DMA-accessible internal SRAM for the managed strips. The direct ESP32
payload transactions require DMA-compatible source alignment and disable
automatic DMA bounce buffers. The bus retains the submitted managed byte array
until completion. The renderer draws into the spare strip during a queued
transfer. External storage is supported by synchronous direct writes when
its address meets the bus requirements. Queued direct writes use managed
storage. On an unsuitable source the transfer reports failure.

The split-clock benchmark now runs staged controls and direct DMA in one
boot for each transfer limit. Mean milliseconds per frame, staged → direct,
across twelve frames including the final DMA wait:

| Max transfer bytes | 36-row buffers | Graphics2D | Full UI | Progress bar only |
| ---: | ---: | ---: | ---: | ---: |
| 4,092 | 1 | 40.52 → 31.53 | 41.06 → 31.19 | 4.13 → 3.55 |
| 4,092 | 2 | 43.98 → 34.01 | 43.19 → 33.85 | 4.42 → 3.82 |
| 25,920 | 1 | 32.58 → 23.87 | 33.19 → 23.69 | 3.85 → 3.24 |
| 25,920 | 2 | 26.56 → 17.32 | 28.98 → 19.82 | 4.09 → 3.50 |

The transfer limit sets the maximum pixel transaction size in both modes.
Only the staged path reserves a pixel staging array of that size. With the
25,920-byte limit, direct mode uses 25,920 bytes of raster storage for one
strip and 51,840 for two. The corresponding staged totals are 51,840 and
77,760 bytes. These figures exclude object headers, bus descriptors and UI
state. Direct mode renders narrow damage with a compact row pitch. A padded
source is transmitted one row at a time to avoid sending padding.

All 24 final workload hashes matched the established panel readbacks. All
twelve full RGB565 patterns passed (1,555,200 pixel comparisons, half in
direct mode), and every timed loop reported zero managed arena allocations.
[Raw timings and readbacks](results/baguette_s3_st77916_direct_dma_2026-11-29.log).

### Direct DMA at 40 and 80 MHz on the Baguette S3

The split-clock benchmark also runs direct DMA at 80 MHz with 4 MHz reads.
The following pairs show mean milliseconds at 40 → 80 MHz and the percentage
reduction in elapsed time. Each measurement covers twelve updates, including
DMA completion. Both speeds use 36-row RGB565BE strips, the same scenes and
the same 4 MHz readback configuration on the open bus. Pixel readback is
outside the timed loops.

| Max transfer bytes | Draw buffers | Graphics2D redraw | Full UI redraw | Progress bar only |
| ---: | ---: | ---: | ---: | ---: |
| 4,092 | 1 | 31.81 → 24.96 (21.5%) | 31.37 → 24.98 (20.4%) | 3.58 → 3.17 (11.4%) |
| 4,092 | 2 | 34.17 → 28.07 (17.8%) | 34.08 → 28.27 (17.0%) | 3.85 → 3.44 (10.8%) |
| 25,920 | 1 | 23.86 → 17.24 (27.7%) | 23.75 → 17.18 (27.7%) | 3.25 → 2.82 (13.2%) |
| 25,920 | 2 | 17.33 → 14.44 (16.7%) | 19.79 → 14.43 (27.1%) | 3.49 → 3.08 (11.8%) |

At each direct write clock all twelve final workload samples matched the
reference hashes. Three patterns for each of two transfer limits gave
777,600 pixel comparisons per clock, all correct on this board and wiring.
All timed loops reported zero managed arena allocations. The capture also
includes the two staged 40 MHz controls.
[Raw timings and panel checks](results/baguette_s3_st77916_direct_dma_40_80mhz_2026-11-29.log).

### Korvo-1 live and swapped RGB scanout

Build `scanout_esp32_s31_korvo_1.bmx` for `esp32_s31_korvo_1` with
`-r -heap-region psram -heap 512k`. The launcher runs the existing four
presentation cases and ten retained-dashboard cases with one and then two
driver-owned 800×480 RGB565 framebuffers in PSRAM. They occupy 768,000 and
1,536,000 bytes respectively, excluding runtime and driver overhead. The panel
uses the board preset's 18 MHz RGB pixel clock.

Measured intervals over sixteen consecutive VSYNCs averaged
28.25 ms (one buffer) and 28.25 ms (two buffers).
The live framebuffer can be modified during scanout. The double-buffer path
presents at a frame boundary and preserves dirty content for the next draw.
The UI totals include prepare, render and present. Serial reporting and the
benchmark delay between samples are outside those totals. This launcher also
collects temporary objects before each UI frame, outside the timed phases. All values below
are means in milliseconds over five presentation samples or seven UI samples.

| Phase | Case | One live buffer | Two swapped buffers |
| --- | --- | ---: | ---: |
| present | full_frame | 0.18 | 31.77 |
| present | center_32x32 | 0.26 | 14.12 |
| ui_frame | single_status | 2.15 | 17.42 |
| ui_frame | progress_bar | 4.17 | 15.59 |
| ui_frame | dashboard_tick | 21.98 | 43.75 |
| ui_frame | full_redraw | 25.51 | 56.68 |

The presentation pattern matched the established checksum `1705702853`.
Both modes ended with dashboard framebuffer checksum `3071686807`.
These checks hash CPU-visible framebuffer memory. The VSYNC observations
independently confirm that scanout was running.
[All sample timings and checksums](results/esp32_s31_korvo_1_2026-11-29_scanout.log).

### Korvo-1 SRAM strip and direct back-buffer dashboard rendering

Build `strip_scanout_esp32_s31_korvo_1.bmx` with the same board and heap flags
as the scanout launcher above. Both paths use two 800×480 RGB565 PSRAM buffers
(1,536,000 bytes combined) and the 18 MHz RGB clock. The strip path adds
76,800 bytes of internal SRAM. It replays the retained scene for each damaged
strip, copies its pixels to the current PSRAM back buffer, then submits all
dirty rectangles together for a single VSYNC swap.

The board ran the direct control, the 48-row strip and the direct control again.
Each pass used two warmups and seven measured updates per case. Each update
started just after a VSYNC wait. Collection, the initial wait, framebuffer
hashing and serial output were outside the timed interval. Times below are
means in milliseconds, pooling the two direct controls. Total covers state
update through return from presentation, including the driver's dirty-content
preservation for the next draw. Strip render includes the measured copy time.

| Dashboard case | Direct render | Strip render | Of which copy | Direct total | Strip total |
| --- | ---: | ---: | ---: | ---: | ---: |
| single_status | 1.79 | 4.93 | 0.21 | 27.89 | 27.86 |
| dashboard_tick | 19.76 | 86.15 | 4.65 | 36.33 | 117.13 |
| full_redraw | 23.45 | 98.19 | 9.33 | 44.00 | 129.14 |
| arc_gauge | 8.19 | 50.33 | 1.54 | 29.90 | 62.21 |
| sparkline | 5.69 | 16.33 | 2.01 | 30.63 | 30.76 |
| progress_bar | 3.43 | 4.62 | 0.22 | 27.91 | 27.81 |
| arc_gauge_no_ticks | 7.44 | 44.07 | 1.52 | 29.91 | 58.17 |
| arc_gauge_no_text | 7.34 | 45.66 | 1.53 | 29.90 | 58.17 |
| arc_gauge_arcs_only | 6.66 | 39.78 | 1.46 | 29.90 | 58.16 |
| arc_gauge_thin_arc_only | 4.19 | 25.56 | 1.48 | 29.88 | 42.02 |

All 210 measured updates recorded one swap. The full CPU-visible framebuffer
hash, dirty region count and dirty area matched across all three passes for
every case and sample. Each strip update copied exactly two bytes per dirty
pixel. These checks cover framebuffer content and driver submission.

Full redraw required ten strip replays and dashboard tick required eighteen.
The full redraw spent 88.86 ms in strip rendering after subtracting the copy,
compared with 23.45 ms drawing directly. These timings include traversal,
clipping and raster work together. Small updates such as the progress bar
reached the same refresh boundary in both modes.
[Per-frame timings, copy counts and hashes](results/esp32_s31_korvo_1_2026-11-29_strip_scanout.log).

### Korvo-1 dashboard strip-height profile

Build `profile_strip_esp32_s31_korvo_1.bmx` for the same board with
`-r -heap-region psram -heap 512k`. Each pass replays the status prelude of
the ten-case suite before measuring the dashboard tick and full redraw.
The first sweep times the usual render path. The second sweep instruments
the widget tree and backing raster. Both sweep direct PSRAM and 24-, 48-
and 96-row internal SRAM strips in that order. All cases use the two PSRAM
scanout buffers, two warmups, seven samples, a VSYNC-aligned start and one
swap per update. The 112 measured framebuffer hashes, dirty region counts
and pixel counts matched their corresponding samples from the ten-case suite.

Means below are milliseconds. Render includes strip setup, clear and copies.
Update includes prepare, render and presentation through return from the swap.

| Case | Strip rows | Extra SRAM (KiB) | Scene replays | Widget visits / draws | Backing raster calls | Render, probes off | Update, probes off |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full_redraw | direct | 0 | 1 | 18 / 18 | 206 | 23.21 | 44.00 |
| full_redraw | 24 | 37.5 | 20 | 239 / 129 | 1117 | 186.26 | 213.91 |
| full_redraw | 48 | 75 | 10 | 126 / 71 | 605 | 110.42 | 128.76 |
| full_redraw | 96 | 150 | 5 | 71 / 47 | 437 | 80.31 | 100.89 |
| dashboard_tick | direct | 0 | 6 | 56 / 21 | 61 | 18.42 | 36.33 |
| dashboard_tick | 24 | 37.5 | 33 | 324 / 123 | 423 | 141.21 | 165.61 |
| dashboard_tick | 48 | 75 | 18 | 174 / 66 | 226 | 82.83 | 104.84 |
| dashboard_tick | 96 | 150 | 10 | 98 / 37 | 117 | 53.82 | 76.76 |

The instrumented render time splits into the following exclusive costs.
Tree walk is scene time outside timed widget visibility, bounds, container
viewport and paint calls. UI clip covers those visibility, bounds and container
viewport operations. Widget paint covers widget/overlay/focus drawing above
the backing raster, including primitive dispatch, text preparation, Graphics2D
clipping and probe bookkeeping. Raster times the actual buffer drawing calls,
including their own clipping and geometry. Clear times each strip reset.
Other covers everything remaining in Render outside scene, clear and copy,
including strip setup and dirty-region publication. Arc is a subset of raster.
Timing small operations adds overhead, visible by comparing the instrumented
sum with the probes-off render column. Use the breakdown for attribution
within the instrumented sweep.

| Case | Rows | Tree walk | UI clip | Widget paint | Raster | Clear | Copy | Other | Instrumented sum | Of raster, arc |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full_redraw | direct | 0.43 | 0.67 | 6.23 | 18.94 | 0.00 | 0.00 | 0.43 | 26.71 | 6.03 |
| full_redraw | 24 | 4.05 | 5.08 | 91.48 | 101.03 | 8.98 | 9.32 | 12.19 | 232.13 | 68.11 |
| full_redraw | 48 | 2.38 | 2.98 | 43.38 | 55.00 | 6.48 | 9.03 | 7.65 | 126.91 | 34.18 |
| full_redraw | 96 | 1.41 | 1.73 | 33.62 | 39.78 | 5.19 | 9.61 | 4.49 | 95.83 | 22.84 |
| dashboard_tick | direct | 0.93 | 1.17 | 4.44 | 14.52 | 0.00 | 0.00 | 1.02 | 22.09 | 5.53 |
| dashboard_tick | 24 | 5.01 | 5.82 | 44.84 | 81.93 | 14.73 | 4.82 | 16.66 | 173.81 | 61.83 |
| dashboard_tick | 48 | 2.74 | 3.33 | 21.01 | 44.05 | 11.41 | 4.72 | 9.31 | 96.56 | 31.00 |
| dashboard_tick | 96 | 1.64 | 1.95 | 12.31 | 25.07 | 10.11 | 4.55 | 7.08 | 62.72 | 15.63 |

Each full redraw copied 768,000 bytes. Each six-region tick copied 336,184
bytes. Taller strips reduced scene and primitive call counts while copy time
stayed near 9 ms and 5 ms respectively. The gauge arc is particularly sensitive
to replay. Its raster routine computes endpoints for every segment and ring,
then clips the resulting lines. An intersecting strip can therefore repeat
geometry for portions of the gauge outside that strip. The raster probes time
the entire arc call, including geometry, clipping and pixel writes.
[Per-frame profile and controls](results/esp32_s31_korvo_1_2026-11-29_strip_profile.log).

### Korvo-1 cached gauge arc geometry

The strip profile launcher also repeats both sweeps with a 4 KiB arc cache on
the backing raster, allocated from the managed heap in PSRAM. The SRAM strip
budgets remain 37.5, 75 and 150 KiB. To enable the cache in an application,
call `raster.SetArcCacheBudget(4096)` once on the actual drawing buffer.
The two slots fit the gauge track and its current value. A dashboard tick can
replace the changed value geometry on its first draw and reuse it across the
remaining strips. An unchanged gauge can reuse both entries across frames.
The renderer replays the original rounded line segments and rejects segments
whose endpoints both lie outside the same clip edge.

Same-board, same-binary means in milliseconds over seven samples per case.
Render and update times come from the uninstrumented sweeps. Arc time comes
from separate sweeps with backing-raster probes enabled. Update includes
VSYNC presentation and dirty-content preservation. All 224 measured updates
matched the corresponding historical full framebuffer hashes, dirty areas,
dirty region counts, copy counts and bytes, with one swap per update.

| Case | Rows | Render uncached | Render cached | Update uncached | Update cached | Arc uncached | Arc cached |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full_redraw | direct | 23.95 | 19.12 | 43.99 | 44.02 | 6.93 | 1.18 |
| full_redraw | 24 | 166.86 | 97.91 | 189.69 | 129.18 | 78.76 | 3.00 |
| full_redraw | 48 | 98.56 | 65.20 | 128.76 | 100.54 | 39.45 | 1.98 |
| full_redraw | 96 | 72.11 | 49.66 | 100.89 | 72.67 | 26.40 | 1.60 |
| dashboard_tick | direct | 19.59 | 16.57 | 36.31 | 36.34 | 6.34 | 2.66 |
| dashboard_tick | 24 | 147.06 | 85.44 | 173.65 | 117.18 | 71.64 | 4.35 |
| dashboard_tick | 48 | 85.22 | 55.84 | 112.88 | 84.66 | 35.87 | 3.36 |
| dashboard_tick | 96 | 55.15 | 41.52 | 80.77 | 64.67 | 18.07 | 2.87 |

[Per-frame controls and cached runs](results/esp32_s31_korvo_1_2026-11-29_arc_geometry.log).

### Korvo-1 LVGL and Embedded.UI direct dashboard comparison

Both dashboards run sequentially in the same firmware on the 320 MHz S31,
using the same RGB driver, 18 MHz pixel clock and two driver-owned 800×480
RGB565 PSRAM buffers. Both start immediately after waiting for VSYNC and
present once per update. In LVGL DIRECT mode the launcher points one draw-buffer
descriptor at the current physical back buffer, collects the rectangles from
the flush callbacks, then submits one batch to the driver. The driver waits
for the frame boundary and preserves the dirty bounding box in the next back
buffer for both renderers.

Both implementations run the nine status updates, then two warmups and seven
measured samples per case. The LVGL version reads widget bounds from the laid-out
Embedded.UI scene and uses matching Spleen 5×8 bitmaps at 3× and 4× scales.
It updates all three status lamps and text colors, the gauge arc and percentage,
the growing 64-sample history and the progress bar with the same sequence.
LVGL uses its own arc, chart, bar and text drawing plus native invalidation.
The software renderer uses a 96 KiB LVGL allocator pool. Embedded.UI uses the
4 KiB arc cache, a 512 KiB managed PSRAM heap and the Korvo driver's eligible
hardware fills. Both use the existing board build flags (native C compiled at
`-Og`). Font storage, antialiasing and shape rasterization differ between engines.

| Case | Renderer | Mean regions | Mean dirty pixels | Render (ms) | Total update (ms) |
| --- | --- | ---: | ---: | ---: | ---: |
| dashboard_tick | Embedded.UI | 6 | 168,092 | 16.79 | 36.31 |
| dashboard_tick | LVGL 9.3.0 | 11 | 115,575 | 33.90 | 63.92 |
| full_redraw | Embedded.UI | 1 | 384,000 | 19.09 | 44.00 |
| full_redraw | LVGL 9.3.0 | 1 | 384,000 | 56.01 | 100.94 |

Dirty pixels sum the submitted rectangle areas. Render measures the UI render
call (LVGL includes flush-rectangle collection). Total starts before state
mutation and ends after the swap and content preservation. GC, the initial
VSYNC wait, logging and framebuffer hashing are outside the interval.
The 14 Embedded.UI framebuffer hashes matched the earlier cached direct run.
The 14 LVGL hashes matched an independent replay that forced a full redraw
after each state update. A separate framebuffer capture confirmed matching
dashboard layout, labels, gauge reading, history shape and bar extent.

Stage the benchmark with a local [LVGL v9.3.0 release](https://github.com/lvgl/lvgl/releases/tag/v9.3.0)
and an empty scratch directory. From the module root, run:

```sh
python3 benchmarks/graphics2d/lvgl_korvo/prepare.py /path/to/lvgl-9.3.0 /tmp/korvo-lvgl
bmk makeapp -r -board esp32_s31_korvo_1 -heap-region psram -heap 512k -o /tmp/korvo-lvgl.bin /tmp/korvo-lvgl/compare.bmx
```

LVGL is a benchmark-only dependency. The archived sample log includes per-frame
dirty counts, timings and hashes.
[Paired dashboard measurements](results/esp32_s31_korvo_1_2026-11-29_lvgl_dashboard.log).

### Korvo-1 dashboard at -O2 with hardware and software fills

The same firmware ran Embedded.UI with its RGB565 fill accelerator enabled,
Embedded.UI with the callback cleared, then LVGL 9.3.0 with software drawing.
Both Embedded.UI passes used the same 4 KiB arc cache. The enabled pass counted
480 successful PPA fills across setup, the prelude, warmups and measured frames.
The disabled pass recorded zero. These workloads use no image blits.

Use the staging and board build command above. After the initial build,
select `CONFIG_COMPILER_OPTIMIZATION_PERF=y` in the staged board build's
`sdkconfig` and clear `CONFIG_COMPILER_OPTIMIZATION_DEBUG`. Rebuild with the
same command. The final optimization flag in `compile_commands.json` was
`-O2` for all 419 LVGL and 54 other main-component C translation units,
including the generated BlitzMax code, raster primitives and RGB driver.

All times below are seven-sample means in milliseconds. The panel clock,
dual RGB565 PSRAM buffers, one swap per update, state sequence, VSYNC start
and timing boundaries are the same as in the preceding comparison.

| Case | Renderer | Dirty pixels | Render (ms) | Total update (ms) |
| --- | --- | ---: | ---: | ---: |
| dashboard_tick | Embedded.UI, PPA fills | 168,092 | 14.33 | 36.30 |
| dashboard_tick | Embedded.UI, CPU fills | 168,092 | 15.83 | 36.36 |
| dashboard_tick | LVGL 9.3, software | 115,575 | 29.29 | 64.01 |
| full_redraw | Embedded.UI, PPA fills | 384,000 | 17.48 | 43.98 |
| full_redraw | Embedded.UI, CPU fills | 384,000 | 22.77 | 44.35 |
| full_redraw | LVGL 9.3, software | 384,000 | 45.84 | 72.21 |

Using CPU fills added 1.49 ms of render time to the tick and 5.29 ms to the
full redraw. LVGL's software render took 13.46 ms longer than Embedded.UI's
software render on the tick and 23.07 ms longer on the full redraw. Those
differences retain about 90% and 81% of the corresponding render-time gaps
measured with PPA fills enabled. Both Embedded.UI passes stayed within the
same roughly 28.25 ms render deadline. LVGL reached the following refresh
boundary in both workloads.

All 42 measured samples matched the previous comparison for framebuffer hash,
region count, submitted dirty pixels and one swap. Each LVGL hash also matched
a separate replay from the initial state that forced a full redraw every time.
[Per-frame timings and fill counts](results/esp32_s31_korvo_1_2026-11-29_lvgl_dashboard_o2.log).

### Software-only dashboard draw costs on the Korvo at -O2

Two separately linked profile builds run the same direct RGB565 dashboards
with the PPA fill callback disabled and Embedded.UI's 4 KiB arc cache enabled.
Each runs seven measured updates per workload first with counters off, then
with counters on. The first build measures component drawing and the second
measures only raster execution. Both keep all drawing, damage and swaps intact.
All timed samples matched the prior software controls for hash, region count,
dirty pixels and one swap. Both LVGL passes also replayed each measured state
with a forced full redraw and checked its hash.

**Timing boundaries.** The component profile times the gauge's track/value arc
draw requests, the sparkline/series draw, label or text drawing, and filled
shapes with their borders. Chart backgrounds and borders are charged to fills,
gauge text to text, and gauge tick marks to other. Embedded.UI timers wrap the
corresponding widget/Graphics2D calls and physical buffer methods. LVGL timers
wrap label drawing, series drawing, arc/label/rectangle submission, and the SW
draw-task executor. Each executor task is charged by type; a line belongs to
the chart only when its descriptor identifies the chart object. Nested timers
charge each cycle once, including when submission dispatches a different
widget's task. Other is render wall time less these four buckets; it includes
unscoped widget work, traversal, clipping and refresh machinery. State updates,
VSYNC presentation and framebuffer preservation are outside render time.

Mean milliseconds per update. Delta is LVGL minus Embedded.UI.


**Component profile**

| Cost | Tick Embedded.UI | Tick LVGL | Tick delta | Full Embedded.UI | Full LVGL | Full delta |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Gauge arc | 2.37 | 3.07 | 0.70 | 0.97 | 4.16 | 3.19 |
| Chart series | 0.94 | 3.34 | 2.40 | 0.99 | 3.72 | 2.73 |
| Text | 0.92 | 3.37 | 2.45 | 4.83 | 19.52 | 14.69 |
| Fills and borders | 7.96 | 9.34 | 1.37 | 13.08 | 15.22 | 2.14 |
| Other | 4.62 | 11.62 | 7.00 | 3.48 | 9.31 | 5.83 |
| Total render, probes on | 16.80 | 30.72 | 13.92 | 23.36 | 51.94 | 28.58 |
| Total render, probes off | 16.76 | 30.71 | 13.95 | 23.24 | 51.78 | 28.54 |

**Raster-only profile**

| Cost | Tick Embedded.UI | Tick LVGL | Tick delta | Full Embedded.UI | Full LVGL | Full delta |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Gauge arc | 2.30 | 1.80 | -0.50 | 0.92 | 2.55 | 1.63 |
| Chart series | 0.45 | 2.67 | 2.22 | 0.51 | 2.99 | 2.48 |
| Text | 0.53 | 2.70 | 2.16 | 3.00 | 17.11 | 14.11 |
| Fills and borders | 7.52 | 8.17 | 0.66 | 12.73 | 14.66 | 1.93 |
| Other | 6.33 | 15.50 | 9.17 | 6.87 | 13.36 | 6.49 |
| Total render, probes on | 17.13 | 30.84 | 13.71 | 24.03 | 50.67 | 26.64 |
| Total render, probes off | 17.08 | 30.72 | 13.65 | 23.96 | 50.38 | 26.42 |

Text accounted for 14.69 ms (51%) of the full-redraw component gap. The
independent raster-only build measured 14.11 ms extra for text execution.
On the tick, chart and text together accounted for 4.85 ms. LVGL executed
an average of 37 chart line tasks per tick while Embedded.UI sent one
polyline to the buffer. The component gap left 7.00 ms on the tick outside
the four timed categories. This residual has no finer attribution here.

The original uninstrumented firmware was also rerun. Its software render gaps
were 13.48 ms on the tick (15.82 vs 29.30 ms) and 23.01 ms on the full redraw
(22.78 vs 45.78 ms). The separately linked probe builds change absolute timing
even with counters disabled. Their within-build deltas quantify attribution;
individual buckets are estimates for the original firmware.

To reproduce, stage and build a fresh copy of the comparison at -O2 as above.
Then run `python3 benchmarks/graphics2d/lvgl_korvo/instrument.py /tmp/korvo-lvgl`
from the module root. This instruments only the scratch LVGL and generated
C sources. Run `ninja` in the stage's board-specific `.bmx/compare.release.*`
build directory and flash that directory's image using its `@flash_args`.
Repeat in another fresh stage with `--raster-only` for the narrower check.
All 473 main-component C compilation commands in both builds used -O2. Raw
`COST` records precede their sample, contain exclusive cycles at 320 MHz
(320 cycles/µs), and are emitted outside the timed interval. The extra records
after the last LVGL sample come from its full-redraw verification replay.

[Component samples](results/esp32_s31_korvo_1_2026-11-29_sw_cost_detail.log) · [Raster-only samples](results/esp32_s31_korvo_1_2026-11-29_sw_cost_light.log) · [Original firmware control](results/esp32_s31_korvo_1_2026-11-29_sw_cost_control.log).

### Korvo-1 widget damage trace

`damage_esp32_s31_korvo_1.bmx` runs the software-only direct dashboard at
-O2 with the 4 KiB arc cache, then replays the same states, records the UI
rectangles and forces a full redraw for each hash check. The LVGL comparison
launcher also reports per-tick flush rectangles outside its timed interval.
All areas below are submitted rectangle pixels, averaged over the seven tick
samples. Rectangles were assigned to their respective dashboard widgets by
screen position. The sums agree with the per-frame submission counters.

| Widget | Embedded.UI before | Embedded.UI after | LVGL 9.3 |
| --- | ---: | ---: | ---: |
| Gauge | 49,456 | 29,744 | 6,875 |
| Chart | 82,368 | 50,519 | 82,368 |
| Progress bar | 11,968 | 2,206 | 8,944 |
| Status × 3 | 24,300 | 24,300 | 17,388 |
| **Total** | **168,092** | **106,769** | **115,575** |

Originally each value setter dirtied the complete widget. LVGL refreshed
smaller gauge and status regions while refreshing the entire chart.
Embedded.UI now bounds the fixed-range chart damage by the old and new
sample extrema, including evicted samples. Appending can move all existing
points horizontally. Auto-ranging and out-of-range samples retain whole-widget
invalidation. Gauge value damage covers the arc, ticks and all possible rows
of numeric and suffix glyphs, avoiding the unused band down to the static
caption. The rounded bar covers both the old and new moving ends, including
both caps when the shorter width constrains the corner radius.

In the dedicated before/after software-only trace, tick preparation averaged
0.47 → 0.71 ms, render 15.14 → 12.01 ms, and total update 36.18 → 36.06 ms.
The six dirty rectangles averaged 61,323 fewer pixels (36.5%). Full redraw
remained 384,000 pixels (21.70 → 21.85 ms render). Both tick paths reached
the same refresh boundary and the RGB driver preserved content after the swap.
The fresh paired firmware measured 11.83 ms software render and 36.25 ms total
for Embedded.UI versus 30.13 ms and 64.03 ms for LVGL. Each direct pass used
two 800×480 PSRAM RGB565 buffers and one swap per update.

All measured hashes matched the corresponding historical renderer controls;
the before/after Embedded.UI and LVGL full-redraw replays passed.
[Before trace](results/esp32_s31_korvo_1_2026-11-29_widget_damage_baseline.log) · [After trace](results/esp32_s31_korvo_1_2026-11-29_widget_damage_tight.log) · [Paired LVGL trace](results/esp32_s31_korvo_1_2026-11-29_widget_damage_compare.log).

### Pico 2 W and ST77916 at 4 MHz

The staged Pico PIO/DMA path ran the same 360×360 workloads with 36-row
RGB565 strips. Each mean covers 12 updates and includes transfer completion.
The draw buffers used 25,920 or 51,840 bytes, plus the common 4,092-byte
driver staging array. Only the final transfer chunk per strip can overlap
rendering. At full width the staging array holds five complete rows.

| Mean ms per update | One strip | Two strips |
| --- | ---: | ---: |
| Graphics2D redraw | 164.63 | 164.35 |
| Full UI redraw | 165.88 | 164.71 |
| Progress bar update | 4.00 | 4.14 |

The colour bands passed and all 129,600 pixels of a separate test pattern
matched. Both buffer counts reproduced the Baguette panel sample hashes for
all three workloads. All six timed loops reported zero managed arena
allocations. The timing differences are under 1% for full redraws in this run.
[USB capture](results/pico2_w_st77916_36_rows_2026-11-29.log).

### Pico 2 W whole-strip DMA

The same staged RGB565 workloads ran with 4 MHz reads throughout. Increasing
the transaction limit from 4,092 to 25,920 bytes fits all 36 full-width rows
in one pixel DMA submission. The two address-window commands remain separate.
The staging array costs 25,920 bytes in addition to 25,920 or 51,840 bytes of
draw storage. The default bus limit remains 4,092 bytes.

Mean ms per update (12 frames, including completion). Each pair gives one
draw buffer followed by two. Clocks are requested write frequencies.

| Write MHz | Transfer limit (bytes) | Graphics2D redraw | Full UI redraw | Progress bar |
| ---: | ---: | ---: | ---: | ---: |
| 4 | 4,092 | 165.21 / 164.88 | 166.82 / 165.53 | 4.09 / 4.24 |
| 4 | 25,920 | 152.92 / 140.73 | 154.13 / 144.47 | 4.23 / 4.38 |
| 16 | 25,920 | 49.12 / 41.07 | 50.99 / 43.52 | 2.67 / 2.64 |
| 40 | 25,920 | 30.85 / 21.99 | 32.65 / 25.11 | 2.82 / 2.92 |

All four colour-band and full-pattern checks passed (518,400 RGB565 pixel
comparisons). All 24 workload samples matched the historical panel hashes.
Panel reads were outside the timers. All 24 timed loops reported zero
managed arena allocations. Dirty progress updates submit one small region
per frame and finish it before returning, leaving no next strip to overlap.

After the last successful hash, the benchmark hit an array error advancing
the temporary clock list after explicit garbage collections. The generated
loop held the list outside the managed root frame. The revised entry point
calls the four cases explicitly. The capture below includes the error.
[Serial capture](results/pico2_w_st77916_whole_strip_2026-11-29.log).

The revised firmware completed all four cases through `PICO,done`. All
24 panel sample hashes matched the first run and the four full-panel
patterns again had zero mismatches. At 40 MHz writes and 4 MHz reads,
one/two buffers averaged 35.54/26.51 ms for Graphics2D, 37.18/28.25 ms for
full UI redraws and 3.81/3.92 ms for the progress update.
[Completed rerun](results/pico2_w_st77916_whole_strip_verified_2026-11-29.log).

### Pico 2 W direct wire-order DMA at 40 MHz

The ST77916 direct option renders into RGB565BE strips. Pico DMA reads
the strip storage directly. The queued path keeps the managed source
alive through completion. Both modes used a 25,920-byte transfer limit,
36-row buffers, 40 MHz writes and 4 MHz reads. Direct mode saved the
25,920-byte staging array in both buffer configurations.

Mean ms per update, including DMA completion. The firmware ran staged,
direct, direct and staged cases, each with twelve updates per workload
and buffer count (24 updates per reported mean).

| Workload | Staged, one | Direct, one | Staged, two | Direct, two |
| --- | ---: | ---: | ---: | ---: |
| Graphics2D redraw | 34.12 | 31.71 | 24.63 | 22.90 |
| Full UI redraw | 35.30 | 33.07 | 27.23 | 25.12 |
| Progress update | 3.45 | 3.88 | 3.59 | 4.24 |

All 24 panel sample hashes in the 40 MHz comparison matched their
references. The four full-panel patterns had zero mismatches across 518,400
RGB565 pixels. Panel reads followed the timed loops, which each reported
zero managed arena allocations. The capture includes the preceding staged
4 MHz and 16 MHz controls.
[USB capture](results/pico2_w_st77916_direct_dma_40mhz_2026-11-29.log).

### Pico 2 W direct DMA at the PIO clock ceiling

The board reported a 150 MHz system clock. The current quad writer needs
two PIO instructions per clock, giving a 75 MHz payload clock at divider
one. The comparison kept the requested read clock at 4 MHz and used
25,920-byte direct strips. Write-clock order was 40, 75, 75, 40 MHz.
Both speeds received the same two full-panel patterns. All 518,400 RGB565
pixel comparisons and all 24 workload sample hashes passed on this wiring.

Mean milliseconds per update over 24 updates per cell, through DMA
completion. Panel readback ran outside the timers.

| Workload | One strip, 40 MHz | One strip, 75 MHz | Two strips, 40 MHz | Two strips, 75 MHz |
| --- | ---: | ---: | ---: | ---: |
| Graphics2D redraw | 30.99 | 27.20 | 21.77 | 24.20 |
| Full UI redraw | 31.16 | 28.74 | 23.37 | 25.62 |
| Progress update | 3.50 | 4.19 | 3.83 | 4.57 |

Dual-buffer Graphics2D DMA wait averaged 2.08 ms at 40 MHz and 1.44 ms
at 75 MHz. End-to-end timings also reflect variation in CPU rendering:
the two 40 MHz dual-buffer Graphics2D passes took 24.58 and 18.96 ms,
including 8.57 and 6.20 ms in the drawing callback. The difference
between their totals exceeds the mean difference between clocks.
[USB capture](results/pico2_w_st77916_direct_dma_clock_limit_2026-11-29.log).

### Retained labelled gauge

The 97×79 RGB565 gauge uses ten command slots: one background, two arcs,
five lines (ticks, needle and accent) and two bitmap labels. The unit label
has its own rotated, clipped view. Run `python3 tests/run_partial_host.py`
from the embedded module to compare immediate drawing against full-buffer
and seven-row strip replay pixel by pixel at four orientations. A separate
damaged region cuts through the gauge. The fixture also checks capacity,
slot reuse and allocations during the timed loops.

Release build on macOS arm64, mean microseconds per complete gauge over
4,000 frames at orientation zero. Strip timing includes strip clears and
the mock display copying each result into an assembled frame in RAM.

| Path | Immediate | Retained |
| --- | ---: | ---: |
| Full RGB565 buffer | 13.50 | 13.75 |
| Seven-row strips | 105.00 | 69.75 |

Creating the ten-slot list consumed 1,744 managed allocation bytes on this
host, measured across list creation with the font already loaded. The count
includes the list, slot array and preallocated commands. Raster buffers and
referenced assets are separate. All four timed loops allocated zero managed
bytes. Desktop timing uses a millisecond clock over the entire loop.
[Captured results](results/retained_gauge_macos_arm64_2026-11-29.log).

### Sharp Memory LCD on ESP32-P4-NANO

Two 16×12 game pieces move across a static retained star field. Each frame
repairs the old and new positions, including a vertical wrap every 16 frames.
All figures are means over 32 updates. Update time includes rendering and
synchronous presentation and excludes the idle yield. Bytes are calculated
from the driver protocol (52 per row plus two per transaction).

| Update method | Wire bytes/update | 1 MHz ms | 2 MHz ms |
| --- | ---: | ---: | ---: |
| Full repaint and transfer | 12,482.0 | 101.32 | 51.37 |
| Separate dirty rectangles (previous default behaviour) | 1,447.0 | 11.91 | 6.12 |
| Batched dirty rectangles | 723.5 | 6.09 | 3.19 |
| One full-width dirty band | 723.5 | 6.03 | 3.14 |
| Dirty band through 12-row strips | 725.6 | 6.98 | 4.07 |

All timed loops reported zero managed allocations. The separate verification
pass at 1 MHz compared 160 game frames byte-for-byte to independent full
repaints; the strip check assembled the submitted source rows in SRAM.
The LCD is write-only. Host packet tests check addressing, disjoint and
overlapping damage, clipped edges, packet splits, payloads, VCOM, retry
and padded local strides. The benchmark leaves the animation running.

One full Mono1 raster costs 12,000 bytes. A single 12-row strip needs 600
bytes; both use the 1,024-byte packet buffer and the driver has a 32-byte
row mask. The benchmark holds additional full rasters for comparisons.
[Board capture](results/esp32_p4_nano_sharp_400x240_2026-12-03.log).

#### Sky Post parallax scroll

A 400×240 Mono1 airship scene scrolls clouds, mountains, hills and a foreground
fence at different speeds. The P4 redraws the entire landscape each update.
The five modes replay the same 48 phases. Each checks all visible framebuffer
bytes by CRC against a tightly packed raster for that phase. The final DMA
completion is included. The table gives unpaced updates per second.

| SPI MHz | Driver, full | Driver, changed rows | Single DMA, full | Double DMA, full | Double DMA, changed rows |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 2.0 | 15.5 | 27.0 | 15.5 | 19.9 | 43.4 |
| 2.5 | 18.4 | 30.7 | 18.3 | 24.8 | 53.0 |
| 3.0 | 20.9 | 33.8 | 21.0 | 29.7 | 59.5 |
| 4.0 | 25.3 | 38.8 | 25.4 | 39.5 | 66.3 |

Each full frame sends 12,482 bytes. Comparing consecutive frames reduces the
mean to 5,657 bytes (108.75 of 240 rows). The blocking comparison needs a
12,000-byte shadow. The DMA experiment uses one or two 12,480-byte aligned
rasters with space for row headers. The changed-row DMA mode also uses one
12,480-byte packet buffer, for 37,440 bytes of transport and raster storage.
All timed loops reported zero managed allocations. At 4 MHz drawing alone
takes about 14 ms per frame, which limits further gains from faster transfers.

Build the fixture for `waveshare_esp32_p4_nano` with a 192k managed heap.
This capture used ESP-IDF performance optimisation
(`CONFIG_COMPILER_OPTIMIZATION_PERF=y`, `-O2`). The fixture uses SPI2 on
GPIO20/21/22 for clock, data and CS. Rates above the specified 2 MHz maximum
are experimental. The operator noticed no visual issues during the clock
sweep on this setup. The panel is write-only. The original clock sweep and its benchmark-only transport are preserved in
revision `727db54`. The current demo uses the public driver at 2 MHz.

[Demo source](../../tests/hardware/display/sharpmemory_parallax.bmx) ·
[Board capture](results/esp32_p4_nano_sharp_parallax_2026-12-03.log).

#### Sharp changed-row DMA driver

On ESP32, `TSharpMemoryDisplay.OpenDMA()` owns a dedicated SPI controller.
A game can allocate one ordinary full-screen Mono1 raster with
`panel.CreateBuffer()`, draw a frame and call `panel.BeginChangedFrame(frame)`.
On successful return the game can immediately overwrite that raster. The
driver compares it with a private shadow and transmits from a separate DMA
packet. The next submission waits for the previous packet if necessary.
Use `FinishDMA()` when completion matters, `ServiceVCOM()` when idle and
`CloseDMA()` before dropping the display. Existing synchronous presentations
can be mixed with changed-frame submissions. For 400×240 the shadow takes
12,000 bytes and the reusable packet takes 12,480, in addition to the game raster.

| 2 MHz, 48 frames at -O2 | Total ms | Updates/s | Bytes | Managed loop allocations |
| --- | ---: | ---: | ---: | ---: |
| Benchmark-only transport | 1106.27 | 43.39 | 271,536 | 0 |
| Public driver | 1107.95 | 43.32 | 271,536 | 0 |

The board checked the CRC of every source frame. The final CRC was
3179616415 in both runs. Startup also exercises a full submission, immediate
source reuse, disjoint first and last rows, identical frames, and mixing a
synchronous region update with DMA. After timing, the fixture closes with
a transfer queued, reopens the controller and runs the animation at 30 fps.
The host packet test independently decodes row addresses and payloads from
padded sources. The LCD itself has no readback.

[Public-driver board capture](results/esp32_p4_nano_sharp_driver_dma_2026-12-07.log).

### Korvo coverage fonts and antialiased geometry at -O2

The S31 ran at 320 MHz with two 800×480 RGB565 PSRAM scanout buffers
and one swap per update. Each pass began immediately after VSYNC. The launcher
checks the bounds of all 18 widgets across all four Embedded.UI modes. The
scene, update sequence and seven measured samples per case match the earlier
dashboard. Embedded.UI submitted a mean 106,769 dirty pixels per tick and
LVGL 115,575. Full redraws submitted 384,000 pixels.

| Mode | Tick render ms | Tick total ms | Full render ms | Full total ms |
| --- | ---: | ---: | ---: | ---: |
| Embedded.UI, bitmap and aliased shapes | 12.26 | 36.07 | 21.88 | 43.98 |
| Embedded.UI, bitmap and smooth shapes | 18.32 | 36.09 | 29.54 | 72.24 |
| Embedded.UI, four-bit text and smooth shapes | 19.63 | 36.10 | 32.81 | 72.25 |
| Embedded.UI, four-bit text, smooth shapes and PPA fills | 18.19 | 36.23 | 27.19 | 72.26 |
| LVGL 9.3, same four-bit glyphs | 31.21 | 63.81 | 47.30 | 72.58 |

With both quality options, all seven Embedded.UI ticks met the first ~28.25 ms
refresh boundary. All seven full redraws crossed it. Total time includes the
swap and preserving the dirty bounding box in the next back buffer.
Incremental frames matched forced full redraws for every case and renderer.
Each captured PNG independently decodes to its board-reported RGB565 hash.

The four-bit glyphs come from area-filtering Spleen 32×64 to the dashboard's
native 15×24 and 20×32 cells. Together the two printable ASCII EBF2 assets use
51,744 bytes in flash. The text and gauge look close to LVGL in the captures.
The gauge's solid ring removes the gaps in the segmented bitmap version.
Widget styling, lamp outlines and exact chart geometry still differ.

The first smoothed implementation interpolated lines using floating point
and evaluated radial and angular coverage per pixel. On the same board it
averaged 21.07 ms per tick and 35.98 ms per full redraw with four-bit text.
The final path advances integer line coverage, batches the chart polyline
and emits opaque arc spans without reading the destination. The RGB565 text loop skips transparent nibble pairs and uses aligned
16-bit reads and writes where possible. The overall measured difference was
1.44 ms per tick and 3.17 ms per full redraw. Build layout
also affects these small differences, as the control timings show. Both
implementations produced the same hash for the captured full frame. Some
intermediate frames differ at coverage-rounding boundaries.

Use the existing LVGL staging command with the additional `--coverage` flag
and build `coverage.bmx` in the stage. Use the board, heap and ESP-IDF
performance optimisation settings from the paired -O2 comparison above.
The serial capture labels 0 as bitmap, 1 as fully smoothed and 3 as smooth
geometry with bitmap text. Mode 4 adds PPA fills to mode 1. Setup and the timed
pass recorded 306 successful hardware fills. Every output hash matched mode 1.
The 27.19 ms full render fits inside a refresh period, but the end-to-end timings
still place all seven swaps at the following boundary. The timing does not
isolate the exact handoff cutoff. Framebuffer capture runs outside the timers.
Run `lvgl_korvo/capture_frames.py LOG OUTPUT_DIR` with Python on the raw UART
log to decode and verify the PNGs.

[Before optimisation](results/esp32_s31_korvo_1_2026-12-09_coverage_initial.log) ·
[Before aligned RGB565 writes](results/esp32_s31_korvo_1_2026-12-09_coverage_before_word_writes.log) ·
[Final board timings](results/esp32_s31_korvo_1_2026-12-09_coverage.log) ·
[Matched crops](results/korvo_coverage_2026-12-09/comparison.png) ·
[Bitmap](results/korvo_coverage_2026-12-09/bitmap.png) ·
[Smoothed](results/korvo_coverage_2026-12-09/coverage.png) ·
[LVGL](results/korvo_coverage_2026-12-09/lvgl.png).

## Pivoted sprite rotation on the Korvo

Build `pivot_needle_korvo.bmx` for `esp32_s31_korvo_1` with the 512 KiB
PSRAM heap and ESP-IDF performance (-O2) settings used above. The scene draws
a 9 × 89 RGB888 needle with a black colour key, an axle at (4, 78), a circle
and a hub in a 181 × 181 region. It first draws into the PSRAM back buffer,
clears it, then reconstructs the same region through a 24-row internal SRAM
strip (38,400 bytes). It compares FNV-1a hashes over all 768,000 framebuffer
bytes for each angle, then animates the needle on the panel.

At 37.5°, both paths produced hash 1380385464. The needle draw took
20.20 ms direct and 38.76 ms summed across strip callbacks. Drawing the
complete dial region took 21.31 ms direct and 54.00 ms with strip replay and
copies. Each timing is a single observation. Hashing, the preceding full
clear and presentation are outside the timed update. The capture verifies
the framebuffer before scanout.

[Seven angles, framebuffer hashes and timings](results/esp32_s31_korvo_1_2026-12-10_pivot_needle.log)

### Profiling the needle draw

The updated launcher takes three samples per angle, checks each full and strip
frame against the seven historical hashes, and runs three extra controls at
37.5°. Use the same -O2 build settings. Medians in milliseconds on the S31:

| 37.5° measurement | Before | After | Speedup |
|---|---:|---:|---:|
| Direct needle draw | 13.011 | 1.047 | 12.4× |
| Needle summed across 24-row strips | 32.115 | 3.996 | 8.0× |
| Direct dial update | 14.109 | 2.251 | 6.3× |
| Strip dial update including copies | 47.298 | 20.092 | 2.4× |

On the baseline, making every texel match the colour key took 5.848 ms
direct and 15.625 ms across strips. An all-zero visibility mask, which exits
before colour decoding, took 3.411 and 11.662 ms. Skipping the sprite call
cost 0.001 and 0.011 ms inside the timer. The controls use separate assets
and include method dispatch. Differences estimate groups of operations.
The direct needle timings at 0° and 37.5° were within 0.44 ms of each other
before optimization. The earlier 20.197 ms reading was one sample from the
original launcher. The table compares runs of the same profiling launcher.

The optimized path resolves the writable raster once per draw and performs
sampling, key comparison, RGB565 packing and stores in one portable C loop.
A strip exposes its storage origin and actual stride, so the sampler clips
to that window. Unmasked, untinted, fully opaque RGB888 and RGB565 sources
qualify, including colour-keyed images. Blending, indexed assets and rotated
view adapters retain the general path. Hardware, display clocks, the strip
capacity and the sampling rule are unchanged across the two profiling runs.
The dial timings exclude hashing and VSYNC presentation.

[Baseline samples and controls](results/esp32_s31_korvo_1_2026-12-10_pivot_profile_before.log) ·
[Optimized samples and controls](results/esp32_s31_korvo_1_2026-12-10_pivot_profile_after.log)

### Korvo strip background and replay costs

At 37.5°, phase timers around the eight 24-row callbacks measured 2.97 ms
clearing scratch storage and 2.57 ms drawing the uniform dial background.
The outline took 1.88 ms, the hub 1.41 ms and the needle 3.85 ms. Preparing
the clip and strip bounds took 1.24 ms. Saving and restoring state took
0.30 and 0.40 ms respectively. Submission took 2.24 ms including 0.88 ms
inside the copy. These are medians of three observations in a diagnostic
build. Scene subtotals include their associated drawing-state calls.

The launcher compares both background strategies in one -O2 firmware.
It alternates their order between samples, clears the PSRAM destination
before each reconstruction, and checks all 768,000 framebuffer bytes by hash
against direct drawing and the saved result. With a solid background, the
renderer initialises the strip to the dial colour and the scene draws the
outline, needle and hub over it. Both paths copy the same 65,522 bytes.

At 37.5° the median complete strip update fell from 20.627 to 17.918 ms
(13.1%). The direct control took 2.120 ms. Across all seven angles the
saving was 2.51–2.87 ms. Timings cover reconstruction and copying into
the scanout back buffer and exclude hashing and VSYNC. The separate phase
build used temporary timing probes inside the replay loop. Its absolute
frame times differ from the paired build.

[Replay phase measurements](results/esp32_s31_korvo_1_2026-12-10_replay_phases.log) ·
[Paired solid-background timings and hashes](results/esp32_s31_korvo_1_2026-12-10_replay_background.log)

### Moving and rotating sprite damage on the Korvo

Build `sprite_damage_korvo.bmx` for the S31 Korvo-1 with the 512 KiB PSRAM
heap and ESP-IDF performance optimisation (-O2). The launcher first renders
each pose from scratch and hashes the entire 800 × 480 RGB565 frame. It then
starts each strategy from the same initial frame and applies seven consecutive
transitions. They include a small tick, large rotations, translation and a
359° to 1° wrap. The dial background and outline, colour-keyed needle and hub
are repainted in painter order under each clip.

Each update starts just after a VSYNC, plans damage, renders directly or via
one 24-row SRAM strip, and submits one preserving swap. The hash check on the
synchronized back buffer runs after timing. All 126 timed updates matched
their per-pose reference. The stationary-centre 0°, 37.5° and 90° poses also
matched the earlier needle benchmark hashes.

Medians of three runs per strategy are shown below. Pixels count the unique
area requested. Rendering two overlapping rectangles replays the overlap
twice, which is reflected in the measured strip-copy bytes. Direct rendering
writes to PSRAM in place. Render times exclude planning and presentation;
total times include both and the driver's post-swap back-buffer preservation.

| Transition | Strategy | Pixels | Strip-copy bytes | Direct render / total (ms) | Strip render / total (ms) |
|---|---|---:|---:|---:|---:|
| 0° → 1.2° | Full dial | 32,761 | 65,522 | 2.04 / 29.25 | 17.07 / 29.23 |
| | Separate | 979 | 3,560 | 2.65 / 27.63 | 17.58 / 27.63 |
| | Merged | 979 | 1,958 | 1.44 / 27.64 | 9.02 / 27.64 |
| 90°, move (−12,+150) | Full dial | 32,761 | 65,522 | 2.23 / 29.23 | 16.11 / 29.22 |
| | Separate | 1,602 | 3,204 | 2.29 / 28.39 | 5.52 / 28.39 |
| | Merged | 16,059 | 32,118 | 1.84 / 28.38 | 13.36 / 28.38 |

For the small tick the two boxes cover many of the same rows, so merging
avoids replaying four strips twice. For the large translation the horizontal
needle occupies two short, widely separated bands. Separate rectangles avoid
replaying strips between them. Direct rendering still favoured one merged
draw for that move. These observations depend on both the damage geometry
and the cost of invoking the scene. The public bounds query allows either
policy. The existing bounded dirty tracker keeps its normal merge rules.

The Korvo RGB driver preserves the enclosing dirty rectangle in the alternate
PSRAM buffer after a swap. For the large translation that adds 32,118 bytes
of PSRAM-to-PSRAM copying for either damage-only strategy, separate from the
strip-copy column. All measured updates completed on the next refresh,
with total times of 27.58–29.25 ms across the run.

[All seven transitions, timings and framebuffer hashes](results/esp32_s31_korvo_1_2026-12-10_sprite_damage.log)

### Choosing sprite damage automatically

Strategy 3 in `sprite_damage_korvo.bmx` uses `TSpriteDamagePlan`. It scores
one enclosing rectangle and two separate footprints by their submitted area
plus a fixed budget for each scene replay. The launcher uses 32,768 equivalent
pixels per direct replay and 4,096 per 24-row strip replay. These are estimates
chosen for this dial from the preceding forced-strategy measurements. They
are workload parameters supplied by the application.

The paired -O2 run retained all seven transitions, three samples, both PSRAM
scanout buffers and one preserving VSYNC swap per update. It ran the three
forced strategies and the planner in the same firmware. Before each frame
the launcher calls CollectObjects() outside the timer and waits for VSYNC.
This limits timing changes from allocating serial report strings between
frames. Compare columns within this run. All 168 full-frame hashes also
matched the preceding run.

| Transition | Path | Full render | Separate render | Merged render | Automatic render | Automatic plan / total |
|---|---|---:|---:|---:|---:|---:|
| 0° → 1.2° | Direct | 1.55 ms | 1.77 ms | 1.03 ms | 0.99 ms | 0.36 / 27.63 ms |
| | 24 rows | 9.47 ms | 8.87 ms | 4.80 ms | 4.62 ms | 0.38 / 27.63 ms |
| 90°, move (−12,+150) | Direct | 1.59 ms | 1.48 ms | 1.25 ms | 1.23 ms | 0.29 / 28.34 ms |
| | 24 rows | 8.79 ms | 2.98 ms | 7.35 ms | 2.85 ms | 0.36 / 28.34 ms |

Values are medians of three. The automatic policy merged every direct update.
For strips it merged poses 1, 2, 3 and 7 and split poses 4, 5 and 6. On each
of the 14 path/transition combinations it picked the strategy with the lower
forced median render time. A given choice runs the same drawing operations
as its forced counterpart. Small timing differences reflect run variation.
The planning column includes both bounds queries, clipping, scoring, and
reading the output rectangles for the benchmark. The strip copied 1,958
bytes for the small tick and 3,204 for the large move. The RGB driver's
post-swap preservation still copies the enclosing region.

[Paired timings, decisions, bytes and hashes](results/esp32_s31_korvo_1_2026-12-10_sprite_scheduler.log)

### Opaque panel culling in retained command lists

Build `retained_occlusion_korvo.bmx` at -O2 for the S31 Korvo-1 with the
512 KiB PSRAM heap. The 320 × 176 scene has two clipped gauges with gradient
backgrounds, antialiased arcs and lines, and scaled bitmap labels. Two solid
panels either cover the gauges or sit below them. All lists record the same
15 commands. The opt-in list reserves two cover slots. Before each sample
the launcher records the list again, collects outside timing, and times
preparation separately. Paired runs alternate which list draws first.

| Scene | Path | Default render | Prepared render | Prepared commands |
|---|---|---:|---:|---:|
| Gauges covered | Direct PSRAM | 10.019 ms | 2.393 ms | 5 |
| Gauges covered | 24-row SRAM strip and copy | 24.434 ms | 10.863 ms | 5 |
| Gauges visible | Direct PSRAM | 9.628 ms | 9.732 ms | 15 |
| Gauges visible | 24-row SRAM strip and copy | 24.377 ms | 24.536 ms | 15 |

Medians of five samples. The 15-slot lists used 2,832 and 2,976 arena bytes
at creation. The preparation call on the enabled list took 0.067–0.077 ms
across the four medians. Allocation counts stayed constant through preparation
and rendering. The table measures replay before the swap. Total updates,
including VSYNC and preserving the back buffer, took 29.57–30.07 ms.
All 40 back-buffer hashes matched the default direct path for the respective
scene (925334661 covered, 783678341 visible). The no-overlap control had no
commands to omit and gained no render time.

[Paired timings, allocation sizes and framebuffer hashes](results/esp32_s31_korvo_1_2026-12-10_retained_occlusion.log)

## Opaque dashboard overlay on the S31 Korvo-1

Build `ui_overlay_korvo.bmx` for `esp32_s31_korvo_1` at -O2 with a 512 KiB PSRAM heap. The benchmark uses the dashboard tick and full redraw from `ui_frame_benchmark_core.bmx`. A rectangular overlay covers the gauge while the gauge, chart, progress and status indicators continue to update. Each configuration starts from a fresh dashboard and measures five frames after two warmups per workload.

Both paths use the same two 800×480 RGB565 PSRAM scanout buffers. The strip path draws into 24 SRAM rows (38,400 bytes) and copies each strip into the back buffer. Timing starts after VSYNC. Render includes strip copies, and total includes preparing the update and presenting it with one preserving swap. Framebuffer hashing runs outside the timer.

| Overlay | Path | Update | Render off (ms) | Render on (ms) | Total off (ms) | Total on (ms) |
|---|---|---|---:|---:|---:|---:|
| Absent | Direct | dashboard tick | 14.605 | 14.632 | 35.621 | 36.995 |
| Absent | Direct | full redraw | 20.907 | 20.943 | 42.851 | 45.514 |
| Absent | 24-row strip | dashboard tick | 86.492 | 86.161 | 120.261 | 120.260 |
| Absent | 24-row strip | full redraw | 139.804 | 139.535 | 184.115 | 158.529 |
| Gauge covered | Direct | dashboard tick | 15.640 | 8.079 | 36.992 | 35.633 |
| Gauge covered | Direct | full redraw | 22.182 | 15.268 | 45.520 | 42.845 |
| Gauge covered | 24-row strip | dashboard tick | 90.601 | 38.119 | 121.656 | 63.757 |
| Gauge covered | 24-row strip | full redraw | 146.852 | 67.759 | 186.776 | 99.343 |

Times are medians. All 80 measured frames matched the dirty pixel count and full-frame FNV-1a hash of the corresponding direct run with culling disabled. The final full redraw hashed to 2894205518 with the overlay and 2189025493 without it. Dismissing the overlay restored 2189025493 on both paths.

[Per-frame timings, dirty pixels and framebuffer hashes](results/esp32_s31_korvo_1_2026-12-10_ui_overlay.log)

### Suppressing hidden widget invalidation

The same launcher also runs the covered dashboard tick with paint culling
enabled and compares hidden-damage suppression off and on. Both modes use the
same model sequence, five measured ticks, two warmups and one preserving swap
per tick. The suppression run dismisses the overlay immediately after the last
tick. It checks the restored framebuffer against the uncovered dashboard.

| Path | Median dirty pixels off → on | Median render off → on | Median total off → on |
|---|---:|---:|---:|
| Direct PSRAM | 104,504 → 74,760 | 8.483 → 7.358 ms | 35.632 → 35.646 ms |
| 24-row SRAM strip | 104,504 → 74,760 | 39.000 → 29.142 ms | 63.751 → 63.750 ms |

Each measured tick saved 29,744 dirty pixels. All five per-tick hashes matched
the baseline on both paths. After dismissal both paths restored 2189025493.
The shorter render left more time before presentation at VSYNC. Median total
update time was essentially unchanged.

[Per-tick measurements and dismissal hashes](results/esp32_s31_korvo_1_2026-12-10_overlay_damage.log)

### Overlay covering the right half of the gauge

The half-width case (`visible=2`) positions the left edge of the overlay at
the gauge midpoint and leaves the other dashboard widgets visible. Both paths
use paint culling, the same deterministic ticks, -O2 and one preserving VSYNC
swap per update. Medians cover five measured ticks after two warmups.

| Path | Dirty pixels off → on | Render off → on (ms) | Total off → on (ms) |
|---|---:|---:|---:|
| Direct PSRAM | 104,504 → 89,632 | 16.331 → 15.010 | 35.643 → 37.006 |
| 24-row SRAM strip | 104,504 → 89,632 | 95.502 → 89.357 | 121.665 → 120.294 |

Trimming removed 14,872 pixels on every tick. All five per-tick framebuffer
hashes matched the untrimmed direct reference on both paths. The last covered
frame hashed to 714600734. Dismissal immediately after the tick restored
2189025493, matching the dashboard rendered without an overlay.

[Timing samples and dismissal hashes](results/esp32_s31_korvo_1_2026-12-10_overlay_trim.log)

## Rotating a widget group on the S31 Korvo-1

`ui_rotated_group_korvo.bmx` rotates a 128×96 RGB565 source containing a
label and gauge in a 180×180 slot. Its reusable source costs 24 KiB for
pixels. The program uses the existing two scanout buffers and one preserving
swap per update on both the direct PSRAM path and the 24-row SRAM strip path.
The six angles advance by 37.5° each. At 150° the gauge value also changes,
which refreshes the source before compositing. Each row times one UI render
(including strip copies) and hashes the whole framebuffer after presentation.

At -O2, angle-only renders took 4.83–5.31 ms direct and 12.49–13.43 ms in
strips. The combined gauge and angle change took 14.04 and 19.73 ms
respectively. All six pairs of framebuffer hashes matched.

[Per-angle render times and hashes](results/esp32_s31_korvo_1_2026-12-10_rotated_group.log)

## Rotated slider update cadence on the S31 Korvo-1

Build `ui_slider_profile_korvo.bmx` with the same release board settings as
`ui_rotated_slider_korvo.bmx` (512 KiB managed heap in PSRAM, generated code
at -Og, 100 Hz FreeRTOS tick). All three sliders have a 320×48 control,
272-pixel track and screen center at (400, 197). Modes 0 and 1 use the same
group layout at 37° and 0°. Mode 2 puts the slider directly in a row.

Each pass reads the real GT1151 through PollSystem and substitutes a repeatable
one-step contact movement. This measures one changing contact per loop with
the normal coalescing, serial value message, status label update, preserving
swap and Delay(5). Six warmups precede 32 checked moves per configuration.
The contact coordinates are replayed. The physical touch scan interval and
finger-to-light latency are outside this measurement.

Normal presentation (`split=0`), arithmetic means in milliseconds:

| Slider | Callback interval | Poll and touch dispatch¹ | UI render | Present | Delay | Submitted pixels |
|---|---:|---:|---:|---:|---:|---:|
| Group, 37° | 56.26 | 4.99 | 19.19 | 26.90 | 5.02 | 384,000 |
| Group, 0° | 56.57 | 3.64 | 8.54 | 39.19 | 4.79 | 384,000 |
| Direct, 0° | 28.14 | 3.27 | 4.92 | 14.55 | 5.02 | 40,960 |

¹ Sum of `poll_us` and `dispatch_us`, including the callback and other
pre-render UI work. For the 37° group, these comprise 1.90 ms in PollSystem
(including 0.90 ms in the controller read) and 3.10 ms before Render
(including 1.12 ms in the callback, of which 0.70 ms was serial printing).
Layout accounted for 0.80 ms of render time. The callback interval spans
successive loops. Loop time is separately recorded in the log.

The group invalidates its whole slot when its slider changes. The outer column
stretches the slot across the 800-pixel width. At 330 rows it already exceeds
the Graphics2D 60% threshold for a full-frame present. Turning the group to
0° reduced rendering by 10.65 ms but both presentations landed about two
refresh periods apart. The direct slider ran about one refresh apart.

In a second pass (`split=1`), the benchmark times a synchronized discard
swap and immediately reproduces the driver's row copy into the new back
buffer. The RGB scanout window is full-screen in both passes for these
inputs. The normal path uses the driver's own preserving operation.

| Slider | Swap including wait (ms) | Preservation copy (ms) | Pixels copied |
|---|---:|---:|---:|
| Group, 37° | 14.33 | 16.70 | 384,000 |
| Group, 0° | 19.61 | 16.64 | 384,000 |
| Direct, 0° | 6.49 | 7.26 | 176,800 |

Wait time depends on when rendering finishes relative to scanout. These are
measurements from the second pass. The ordinary slider and label submit two
dirty regions, and the RGB driver preserves their enclosing rectangle.
Both passes finished with framebuffer hash 3564575189 for 37° and
1091541841 for both horizontal sliders.

[Per-update microseconds, damage counts and completion hashes](results/esp32_s31_korvo_1_2026-12-10_slider_profile.log)

### Mapping slider damage through the group rotation

The paired run used the same launcher, status label, 100 Hz tick, -Og build
and preserving two-buffer presentation as the cadence profile. The baseline
used the whole-slot renderer at `d449b0a` with the additional hash pass.
The new renderer invalidates the slider's swept thumb bounds in the cached
source and maps the source damage into its layout slot using the rotated
image sampler's conservative bounds. The zero-degree path translates the
source rectangle directly.

| Group | Mean dirty pixels, before → after | Mean render (ms) | Mean update loop (ms) | Mean callback interval (ms) |
|---|---:|---:|---:|---:|
| 37° | 384,000 → 29,815 | 19.18 → 9.48 | 56.31 → 42.86 | 56.26 → 42.51 |
| 0° | 384,000 → 27,747 | 8.46 → 4.84 | 56.28 → 28.14 | 56.57 → 28.45 |

Each mean covers 32 normal-path value changes after six warmups. Update loop
time includes polling, presentation and the demo's Delay(5). The 800×32
status label accounts for 25,600 of the remaining dirty pixels. The panel
driver still preserves the enclosing rectangle of the label and thumb damage,
averaging 164,000 pixels copied at 37° and 176,000 at 0°. At 37° half of the
mapped callback intervals were about 30 ms and half were about 50–60 ms.

In separate untimed-for-comparison sweeps, the full RGB565 framebuffer
hash matched the corresponding baseline at every value from 14 through 51
for each angle (76 pairs). Value 51 hashed to 3564575189 at 37° and
1091541841 at 0°.

[Paired per-update measurements and per-value framebuffer hashes](results/esp32_s31_korvo_1_2026-12-10_slider_damage.log)

### Preserving sparse slider damage across two Korvo scanout buffers

With the same mapped damage, the RGB driver now chooses between copying the
submitted rectangles and copying their enclosing box after the swap.
It estimates the work as copied pixels plus 16 pixel equivalents per row copy.
This is a heuristic. Overlap counts once per copy, and a tie selects the box.
The label and slider damage selected separate copies throughout the measured sweeps.

| Group | Mean RGB565 pixels copied, before → after | Mean copy time (ms) | Mean callback interval (ms) |
|---|---:|---:|---:|
| 37° | 164,000 → 29,815 | 6.69 → 1.09 | 42.51 → 28.14 |
| 0° | 176,000 → 27,747 | 7.25 → 1.00 | 28.45 → 28.14 |

Both firmware runs used -Og, two 800×480 PSRAM buffers, the same VSYNC swap
and 32 timed replay updates after six warmups. Callback intervals come from
the ordinary preserving driver path. A separate diagnostic sweep times the
copy after a discard swap using the same row-copy code and selected geometry.
Copy counts use the chosen rectangles and include any overlap. The 0° case
already averaged about 28 ms between callbacks with the demo delay and swap
wait. The two render paths matched their respective pre-change framebuffer
hashes at all 38 values (14–51) in a separate validation sweep.

[Paired samples and per-value hashes](results/esp32_s31_korvo_1_2026-12-10_sparse_preserve.log)

### Limiting status-label damage to changed text

Paired sweeps used the same two-buffer sparse-copy driver, Korvo slider
benchmark, -Og build, layout requests and 5 ms loop delay. The updated label
compares the glyph and pen position in each string and invalidates the
enclosing bitmap bounds of changed glyphs from both versions. The 800×32
status label formerly dirtied 25,600 pixels per change. It averaged 720 in the
32 measured updates, including changes to both digits at decade boundaries.

| Group | Mean dirty pixels, before → after | Mean copy time (ms) | Mean callback interval (ms) |
|---|---:|---:|---:|
| 37° | 29,815 → 4,935 | 1.091 → 0.244 | 28.137 → 28.135 |
| 0° | 27,747 → 2,867 | 0.997 → 0.166 | 28.136 → 28.134 |

The normal presentation path supplied callback intervals and damage counts.
The driver selected separate rectangles, so preserved pixels equalled dirty
pixels. Copy times come from the matched diagnostic pass after the swap.
Full-frame hashes matched the prior firmware for every slider value 14–51 at
both angles in separate validation sweeps.

[Paired samples and all framebuffer hashes](results/esp32_s31_korvo_1_2026-12-10_label_damage.log)

### Bounded dialog opacity over a changing Korvo gauge

`ui_group_opacity_korvo.bmx` changes the gauge beneath a stationary 176×96
dialog. The translucent overlay host allows underlay damage to repaint. Each
case uses the same gauge sequence, five measured updates after two warmups,
and one synchronized swap per update. Timings are means in milliseconds on
the S31 Korvo-1 at -Og. The total includes preparation, rendering and
presentation after synchronizing the start to VSYNC. Hashing is outside the
timer. Both paths repaint 29,744 dirty pixels per measured update.

| Opacity (0–255) | Direct render | Direct total | 24-row render and strip copy | 24-row total |
|---|---:|---:|---:|---:|
| No dialog | 8.93 | 28.93 | 68.77 | 85.41 |
| 0 | 9.34 | 28.95 | 72.92 | 85.43 |
| 64 | 15.06 | 28.94 | 80.99 | 96.76 |
| 128 | 15.07 | 28.94 | 81.00 | 96.76 |
| 192 | 15.06 | 28.93 | 80.99 | 96.76 |
| 255 | 10.64 | 28.94 | 76.20 | 91.11 |

The group's fixed RGB565 raster costs 33,792 bytes in the managed PSRAM heap.
The 24-row destination adds 38,400 bytes of internal SRAM. Both modes use two
768,000-byte PSRAM scanout buffers. These figures are pixel storage, excluding
widget objects and allocator overhead. Opacity changes reuse the raster.

At 128 opacity, using the RGB565 native blitter on a translated strip reduced
mean strip rendering from 2,039 ms to 81 ms. Each timed frame retained its
reference hash. All five gauge values matched between direct and strip at
each opacity, zero matched the unobstructed scene, and every dismissal
restored the no-dialog final hash of 3186420439. After verification the board
runs the half-opacity gauge demo continuously.

[Paired timing samples and framebuffer hashes](results/esp32_s31_korvo_1_2026-12-11_group_opacity.log)

### Reversing a timed group fade on the Korvo

`ui_group_fade_korvo.bmx` samples group opacity once per update, moves the
gauge, then presents one synchronized RGB565 swap. It first fades 0 → 255 → 0
at a full-range travel time of one second, then reverses a second fade at the
first update at or after 500 ms. The capture records the interval between
consecutive completed presentations. It excludes the initial update, hashing
and serial reporting. Both runs used -Og, two PSRAM scanout buffers and the
same 176×96 cached dialog.

| Render target | Fade | Turn time (ms) | Peak opacity | Intervals | Mean interval (ms) | 95th percentile (ms) |
|---|---|---:|---:|---:|---:|---:|
| Direct | Complete | 1,018 | 255 | 72 | 28.25 | 28.44 |
| Direct | Midway reversal | 509 | 130 | 36 | 28.26 | 28.44 |
| 24-row strip | Complete | 1,018 | 255 | 24 | 84.76 | 84.98 |
| 24-row strip | Midway reversal | 510 | 130 | 13 | 84.78 | 85.12 |

Each dismissal matched an unobstructed full redraw captured before the sweep
at the same gauge value. The complete fades ended at value 73 with hash
781533320. The midway reversals ended at value 27 with hash 1336820000.
After the checks the direct-render demo repeats both sequences.

[Per-update opacity, presentation intervals in microseconds and hashes](results/esp32_s31_korvo_1_2026-12-11_timed_fade.log)

### Where the Korvo fade spends its frame time

The phase launcher replays 32 identical gauge/opacity pairs after three
warmups with one preserving two-buffer swap per update at -Og. Timing and
full-frame hashing use separate passes. The RGB driver's optional task-side
trace (esp32.mod commit `8c186d0`) brackets its blocking frame-complete
semaphore take. The gauge and cached dialog times bracket their widget
draws. Copy time covers the strip-to-PSRAM copy. Other work includes update,
traversal, setup, submission and preservation of dirty pixels for the next
back buffer. The table gives same-binary means in milliseconds.

| Layout | Arc / tick cache bytes | Tiles | Gauge | Dialog | Strip copy | Frame wait | Other | Total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Direct | 0 / 0 | – | 6.71 | 6.32 | 0 | 10.86 | 4.33 | 28.23 |
| Fixed 24 rows | 0 / 0 | 8 | 50.87 | 7.79 | 0.97 | 9.12 | 15.98 | 84.73 |
| Fixed 24 rows | 4096 / 0 | 8 | 15.99 | 7.89 | 0.95 | 15.63 | 16.01 | 56.48 |
| Fixed 24 rows | 4096 / 176 | 8 | 10.46 | 7.80 | 0.96 | 20.76 | 15.62 | 55.60 |
| Adaptive | 4096 / 176 | 2 | 3.97 | 6.52 | 0.89 | 9.74 | 7.11 | 28.23 |

All strip runs reserved the same 38,400 bytes of internal SRAM. The optional
caches cost another 4,272 bytes of managed payload with both enabled. Packing
a narrow region into taller tiles reduces repeated widget traversal and gauge
drawing. Full-width damage still has 24 rows per tile. Finishing the fixed-row
work earlier sometimes just lengthens the wait for the next scanout boundary.

All controls matched the original direct RGB565 hash at each of 32 states
and the post-dismissal hash of 1619791689. In a separate clock-driven run
without the profiling hook, the full fade averaged 28.25 ms direct, 55.75 ms
with both caches and fixed strips, and 28.25 ms adaptive. The midway reversal
averaged 28.26, 55.10 and 28.26 ms respectively. Dismissal matched the
unobstructed gauge in all six cases (781533320 at value 73 and 1336820000 at
value 27). The board repeats the adaptive demo.

[Raw per-state hashes, phase samples and live cadence](results/esp32_s31_korvo_1_2026-12-11_fade_phases.log).
PHASE columns are layout rows, frame index, gauge, dialog, strip copy,
frame wait, update through render, presentation, total, and tile count.
All raw times are microseconds.

### Embedded.UI partial dashboard with adaptive tiles

`ui_adaptive_dashboard_korvo.bmx` runs the retained dashboard through
`TPartialUIContext.Present()`. Fixed and adaptive modes each use 38,400
bytes of internal SRAM, a 4,096-byte arc cache and a 176-byte tick cache.
The Korvo copies each tile into its RGB565 PSRAM back buffer and presents
the dashboard's dirty rectangles in one synchronized swap per update. The
direct framebuffer supplies the reference hashes.

| Workload | Mean tiles, fixed → adaptive | Mean pixels copied | Render and tile copy (ms) | Total update (ms) |
|---|---:|---:|---:|---:|
| Dashboard tick | 25.71 → 9 | 106,769 | 58.71 → 28.05 | 88.88 → 60.60 |
| Full redraw | 20 → 20 | 384,000 | 91.56 → 91.37 | 128.73 → 128.74 |

Means cover seven updates after two warmups per case, following the standard
status-update prelude, at -Og. Timing starts after alignment to VSYNC and stops
after the preserving swap. The full-width redraw fills the same 800×24 tile
in both modes. All seven tick hashes and all seven full-redraw hashes matched
direct rendering in both partial modes. The full redraw hash was 3587622774.

[Per-update timings, tile counts and framebuffer hashes](results/esp32_s31_korvo_1_2026-12-11_ui_adaptive_dashboard.log)

### Adaptive dashboard tick phase profile

On the S31 Korvo-1, the panel period averaged 28.252 ms across 16 VSYNCs.
The dashboard used nine tiles per tick, a 38,400-byte internal workspace, two
RGB565 PSRAM scanout buffers and a preserving swap. Each timed update starts
after a fresh VSYNC. Means below cover seven deterministic states after two
warmups. Rebuild the same launcher with the staged sdkconfig optimization set
to DEBUG for `-Og` and PERF for `-O2`, as in the paired comparison above.
The speed build used `-O2` for all 55 main-component C compilation commands.

| Tick, widget probes disabled (ms) | -Og | -O2 |
| --- | ---: | ---: |
| Start to swap request, including tile copies | 28.38 | 24.95 |
| Driver frame-complete wait | 26.95 | 2.12 |
| Preserve next PSRAM back buffer | 4.77 | 4.76 |
| Other presentation overhead | 0.48 | 0.50 |
| Total | 60.58 | 32.33 |

All seven speed-build ticks completed the swap one refresh earlier. Preservation
runs after frame completion, so it contributes to return latency. The seven
full redraws also gained one period, from 128.75 to 100.50 ms on average.

A separate pass timed DrawScene around each tile, with nested timers for the
gauge and chart. The baseline tick spent 17.65 ms inside DrawScene (5.23 ms
gauge, 3.22 ms chart), 2.99 ms copying tiles, 0.84 ms preparing the update,
8.73 ms in remaining pre-submit work, 25.11 ms waiting, 4.77 ms preserving
and 0.49 ms elsewhere in presentation. This residual includes partial-renderer
and submission overhead outside the timed scene and memory copies. At -O2
the tree took 15.72 ms and tile copies took 2.98 ms. The extra timers moved
five of seven optimized ticks past the deadline. Use the probe-disabled pass
for cadence. These are isolated updates synchronized to VSYNC, not a sustained
animation frame-rate measurement.

Direct, fixed-strip, adaptive and profiled adaptive outputs reproduced the
saved per-state tick and full-redraw hashes in both builds.
[Baseline samples](results/esp32_s31_korvo_1_2026-12-11_dashboard_phase_before.log)
and [speed-build samples](results/esp32_s31_korvo_1_2026-12-11_dashboard_phase_speed.log).

### Adaptive tile clear and VSYNC headroom

The Korvo phase probe timed consecutive sections of PresentRegionOnColor for
each damaged region. The original 8.73 ms residual at -Og measured 9.41 ms
with the added timers. The figures below are actual seven-tick means in ms.
Scene dispatch subtracts the nested DrawScene timer. Local submission subtracts
the nested SRAM-to-PSRAM copy timer. The last row before the total includes
UI scheduling, region dispatch and time outside the instrumented boundaries.

| Before swap, excluding preparation, widgets and pixel copies | -Og before | -O2 before | -O2 after |
| --- | ---: | ---: | ---: |
| Region checks, root transform and mapping | 1.25 | 1.16 | 1.22 |
| Packed layout and first tile setup | 0.35 | 0.32 | 0.24 |
| Tile clear | 3.97 | 3.34 | 0.50 |
| Save state, set viewport and map tile bounds | 1.24 | 1.04 | 0.83 |
| Scene dispatch and timing overhead | 0.30 | 0.38 | 0.30 |
| Restore state | 0.55 | 0.28 | 0.31 |
| Local submission outside pixel copy | 0.85 | 0.64 | 0.60 |
| Tile loop and region finish | 0.28 | 0.34 | 0.36 |
| Outside timed regions | 0.61 | 0.48 | 0.50 |
| Total residual | 9.41 | 7.98 | 4.85 |

All supported adaptive formats encode black with zero bytes. Clearing the
packed raster's current Size() in one memory operation avoids routing a zero
clear through the rectangle fill path. The nonzero background path retains
its color conversion, and fixed strips retain their buffer's Clear behavior.
The workspace still uses 38,400 bytes and the dashboard still copies nine
tiles per tick.

With tile and widget timers disabled, the same-session -O2 control and
optimized builds submitted at 24.955 and 23.497 ms on average. Against the
28.252 ms panel period, nominal headroom grew from 3.30 to 4.76 ms. Minimum
headroom across the seven states grew from 2.42 to 3.90 ms. The actual mean
frame-complete wait after driver submission grew from 2.11 to 3.55 ms.
Total updates averaged 32.33 and 32.32 ms, including 4.76 ms preservation.
Each tick and full redraw matched the saved direct framebuffer hash. Use the
production runs for headroom. The isolated clear speedup comes from separately
linked, more heavily instrumented builds.

To instrument the launcher and renderer in a benchmark checkout, run
`git apply benchmarks/graphics2d/korvo_tile_phase_probes.patch` from the repository root. Use the same build and optimization settings as the
preceding dashboard profile. The serial DETAIL and PHASE records share case
and sample indices.
[Detailed -Og baseline](results/esp32_s31_korvo_1_2026-12-11_tile_clear_og-phase.log),
[detailed -O2 baseline](results/esp32_s31_korvo_1_2026-12-11_tile_clear_speed-phase.log),
[detailed -O2 optimized](results/esp32_s31_korvo_1_2026-12-11_tile_clear_after-phase.log),
[original control](results/esp32_s31_korvo_1_2026-12-11_tile_clear_control.log)
and [optimized control](results/esp32_s31_korvo_1_2026-12-11_tile_clear_final.log).

### Continuous adaptive dashboard cadence

Build `ui_continuous_dashboard_korvo.bmx` at -O2 for the S31 Korvo-1 using
the preceding dashboard configuration. The RGB driver needs the optional
VSYNC trace hook (esp32.mod commit `8c186d0`). All 56 main-component C files
in the captured build used -O2. The benchmark uses the 38,400-byte SRAM
workspace, 4 KiB arc cache, 176-byte tick cache, 512 KiB managed PSRAM heap
and two RGB565 PSRAM scanout buffers. The status prelude and two tick warmups
match the isolated benchmark.

Each sweep advances the gauge, chart, progress and indicators through 240
consecutive ticks. The chart reaches its 64-sample capacity and rolls.
The next tick starts as soon as the preserving swap returns. An ISR counts
physical VSYNC edges. Each interval runs from one swap return to the next,
including the copy into the next back buffer. A difference of two VSYNCs
means the previous dashboard state stayed on screen for one extra refresh.
Sample zero uses the final warmup's swap return as its starting point.
The timed loop buffers counters and does all serial reporting afterward.

| Collection policy | Refreshes for 240 ticks | Missed | Ticks/s | Median interval | 95th percentile | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Automatic | 579 | 339 | 14.67 | 57.19 ms | 113.91 ms | 142.18 ms |
| Collect every 16 ticks, cost included | 473 | 233 | 17.96 | 55.99 ms | 57.38 ms | 57.45 ms |

Both runs measured 35.39 physical refreshes/s and caught the immediately
following refresh on seven ticks. With automatic collection, 180 intervals
spanned two refreshes, seven spanned three, 39 spanned four, and seven spanned
five. Work before swap submission rose from 23.25 ms over the first 32 ticks
to 102.70 ms over the last 32. The run allocated 960 strings and performed
zero collections. With periodic collection the same windows averaged 23.14
and 24.03 ms. This run performed 15 collections. These counters show the
sensitivity to collection policy; they do not attribute time to a particular
allocator call.

In the periodic run, the mean interval included 23.94 ms through submission,
5.25 ms preserving the next back buffer, 0.46 ms of other presentation work
and 26.03 ms waiting for frame completion. Excluding that wait leaves 29.65 ms
of work against a 28.25 ms refresh period. An isolated tick synchronized after
the previous preservation can therefore catch a refresh that a continuous
tick misses.

Both timed runs checked their final whole-buffer hash after stopping the
clock. A separate adaptive replay matched the direct RGB565 framebuffer on
all 240 ticks. The first seven hashes matched the historical sequence and
tick 239 ended at 185133522. After verification the firmware runs the live
dashboard with the normal automatic collection policy.
[Per-tick cadence, collection counters and hashes](results/esp32_s31_korvo_1_2026-12-11_continuous_dashboard.log).

### Continuous dashboard with allocation-free gauge value text

The adaptive tick paints the gauge value twice. Each replay formerly called
the integer-to-string conversion and concatenated its result with the unit.
The dashboard uses a nonempty percent suffix, so these two operations
allocated four managed strings per tick across the two replays. The gauge now
writes digit indices into 11 reusable bytes and draws shared digit strings,
the sign and the configured unit in order. It splits multiline units when
SetUnit is called so wrapped-back line origins and maximum line width match
drawing the original concatenated string.

The 240-tick automatic-collection run used the same -O2 Korvo configuration,
38,400-byte adaptive workspace, preserving swaps and physical VSYNC counter as
the preceding run. All 56 main-component C files used -O2.

| Automatic collection | Original | Reusable digits |
| --- | ---: | ---: |
| Timed string allocations | 960 | 0 |
| Collections | 0 | 0 |
| Physical refreshes / missed refreshes | 579 / 339 | 473 / 233 |
| Ticks/s | 14.67 | 17.96 |
| 95th percentile tick interval (ms) | 113.91 | 57.37 |
| Mean time before submission, first / last 32 ticks (ms) | 23.25 / 102.70 | 23.40 / 24.33 |

The new run also recorded zero timed array allocations. Seven ticks took one
refresh each and the other 233 took two. The mean interval including
preservation was 55.68 ms. The final timed framebuffer hash was 185133522.
[Allocation counters, per-update cadence and replay hashes](results/esp32_s31_korvo_1_2026-12-11_continuous_dashboard_gauge_digits.log).

### Two-stop gradients on the Korvo progress bar

Build `ui_gradient_korvo.bmx` for esp32_s31_korvo_1 at -O2 with a 512 KiB
managed PSRAM heap. The 800×480 panel uses two RGB565 scanout buffers and one
preserving VSYNC swap per update. Fixed 24-row strips and adaptive tiles both
use 38,400 bytes of internal SRAM. A 561×87 rounded bar cycles through 73, 17,
100, 4, 52, 91, 31 and 0 percent. The track is solid in every case.

Mean time from the start of the value update through rendering, including
tile copies but excluding the swap, in ms. This pass invalidates the whole
bar for every style to keep damage equal. The first column used the same
solid workload built against master cad20ec with gradient configuration
removed. Absolute times include code layout differences between binaries.

| Mode | Before, solid | Solid | Horizontal fill | Vertical fill |
| --- | ---: | ---: | ---: | ---: |
| Full | 7.22 | 6.36 | 5.92 | 5.79 |
| Fixed strips | 14.23 | 13.10 | 12.64 | 12.15 |
| Adaptive tiles | 13.31 | 12.11 | 11.63 | 11.14 |

Mean update times including the preserving swap were 29.85–29.88 ms on equal
damage. Using the widget's own damage, adaptive render and copy averaged
8.91 ms solid, 9.20 ms horizontal and 7.91 ms vertical. Horizontal growth or
shrinkage changes the colour of existing pixels as well as the rounded cap.

Each of the 144 checks (three render paths, three styles, eight values and
two damage policies) matched the whole-frame hash of an independently
full-redrawn UI for that state. All solid states also reproduced the pre-change
hashes. No timed update allocated from the managed arena. After verification,
the board animates the horizontal fill with adaptive tiles.
[Solid control](results/esp32_s31_korvo_1_2026-12-12_progress_solid_control.log)
and [gradient measurements and hashes](results/esp32_s31_korvo_1_2026-12-12_progress_gradients.log).

### Labelled scales and surface states on the Korvo

`ui_scale_korvo.bmx` draws a temperature card with horizontal and vertical
scales, a progress bar and a button. It scripts a press, disables the button,
restores it, disables the card, reverses the horizontal scale and restores its
original range. Mode 0 forces a full redraw for every state. Mode 1 uses
normal damage on a full framebuffer. Modes 2 and 3 use fixed strips and
adaptive tiles with the same 38,400-byte SRAM workspace.

On the 800×480 RGB565 Korvo at -O2, all seven full-frame hashes matched the
reference in all three modes. Both restoration steps returned to 751711934.
After the initial frame, the paint passes made zero managed arena allocations.
That check excludes widget configuration and label formatting. The program
then repeats the sequence on the panel. [Serial results](results/esp32_s31_korvo_1_2026-12-12_scale_palette.log).

### Sensor table and entry widgets on the Korvo

Build `ui_sensor_korvo.bmx` for `esp32_s31_korvo_1` with a 512 KiB PSRAM
managed heap and the IDF performance (-O2) profile. The fixture draws a
three-column table, styled heading, decorated two-series plot, keypad and
single-line editor. Mode 0 forces a full redraw at every step. Modes 1, 2
and 3 use natural damage on a full buffer, fixed 24-row strips and adaptive
tiles respectively. Both partial modes use 38,400 bytes of internal SRAM.

| Scripted update | Logical dirty pixels in modes 1–3 | Full framebuffer hash |
| --- | ---: | ---: |
| Initial paint | 384,000 | 607856441 |
| Change reading | 5,040 | 1273055125 |
| Show alarm edge | 126 | 2751014510 |
| Clear alarm edge | 126 | 1273055125 |
| Restore reading | 5,040 | 607856441 |
| Edit station name | 23,680 | 693661393 |
| Cancel edit | 23,680 | 607856441 |

Each hash matched the forced redraw. The fixture checks that painting each
update after setup makes zero managed arena allocations. Damage counts are UI
rectangles before replay. Each sample performs a full scanout-buffer swap for
hash verification. [Korvo serial capture](results/esp32_s31_korvo_1_2026-12-12_sensor_table.log).

The portable Sharp wire test submits the same 120×42 reading-cell and 3×42
alarm-edge changes on a 400×240 Mono1 surface to the synchronous row-region
driver with a recording SPI transport. Both generated 42 physical rows and
2,186 packet bytes. Comparing framebuffer bytes before and after showed six
rows with changed pixels for the reading and 41 for the alarm. The bottom
divider was already lit. These counts distinguish damage-based submission
from the smaller payload a row-difference transport could send.

### Korvo home navigation

Set `RunBenchmark` in [home_korvo.bmx](../../examples/home_korvo.bmx) to True.
Build from embedded.mod with the same ESP-IDF performance configuration
described in the Korvo dashboard section above.

```sh
../../bin/bmk-esp32ulp makeapp -r -board esp32_s31_korvo_1 \
    -heap-region psram -heap 512k -o /tmp/home-korvo.bin examples/home_korvo.bmx
```

The example injects taps on the Lights tile, Home tab and Night segment
before measuring six cycles through the four pages and then 24 brightness
steps from 80% to 8%. The second workload changes only the progress bar.
The runs use the two RGB565 scanout buffers on the 800 × 480 S31 Korvo-1.
Serial output is outside the measured loops. Means at `-O2` with the
example's 90% full-frame threshold were as follows.

| Update | Submitted pixels | Change and render | Total including presentation |
| --- | ---: | ---: | ---: |
| Tab selection | 258,408 | 107.09 ms | 141.38 ms |
| Brightness bar | 424 | 2.14 ms | 27.67 ms |

Pixel counts come from Graphics2D dirty regions before presentation. They
exclude internal driver copies. Total time includes collecting the region
counts. The navigation result averages three detail pages and the more
complex home page. It measures programmatic page switches, excluding touch
latency. The test returns to the interactive dashboard after both runs.

#### Navigation profile and glyph rendering

A matched rerun used the same verification harness with the renderer from
`5ce7b84` and with translated text and layout optimizations. Both builds
used ESP-IDF performance optimization (`-O2`), 512 KiB managed PSRAM and
the same two scanout buffers. The earlier 107.09 ms sample above did not
repeat exactly. Use the paired measurements below for the speedup.

| 24-update mean | Original | Optimized |
| --- | ---: | ---: |
| Page change through render | 89.528 ms | 20.442 ms |
| Page change through presentation | 126.079 ms | 55.451 ms |
| Submitted pixels per switch | 258,408 | 258,408 |
| Brightness bar through render | 2.142 ms | 2.185 ms |
| Brightness bar through presentation | 27.674 ms | 27.672 ms |

Separate instrumented runs timed selection, layout, rendering and the glyph
calls inside icon captions. The icon and caption entries below cover just
those DrawText calls. Remaining work includes backgrounds, gradients,
controls, ordinary labels, clip setup and traversal. Timers were removed
for the measurements above.

| Mean per page change (ms) | Original | Optimized |
| --- | ---: | ---: |
| Selection | 0.78 | 0.76 |
| Layout | 7.20 | 2.93 |
| Icon glyphs | 60.15 | 1.23 |
| Caption text | 9.76 | 1.35 |
| Remaining rendering | 15.58 | 15.39 |
| Total through render | 93.46 | 21.66 |

| Destination | Original profiled ms | Optimized profiled ms | RGB565 FNV-1a |
| --- | ---: | ---: | ---: |
| Lights | 45.79 | 17.38 | 3486032602 |
| Heating | 48.21 | 18.75 | 1583901419 |
| Audio | 46.76 | 16.67 | 4139559533 |
| Home | 233.07 | 33.84 | 4062444581 |

Home alone spent 178 ms on icons before optimization. Caption views with
a translated origin used mapped per-pixel coverage and individual fills
for set bits in monochrome glyphs. Graphics2D now translates the pen and
viewport once per string for addressable, unrotated views. Partial buffers
also forward coverage masks into the current raster window. Growing children
whose cross axis stretches can skip measurement during row and column layout.

The original verification pass forced one full redraw per page and hashed
all 768,000 bytes before each swap. It then checked 24 incremental switches
against those references outside the timing loops.
Both builds reported `HOME,verified=24` and the same four hashes. These
are framebuffer checks, independent of the physical panel.

#### Continuous page navigation on the Korvo

The same `RunBenchmark` switch runs the [navigation profile](home_navigation_profile.bmx).
Each mode warms up with one complete cycle, then selects Lights, Heating,
Audio and Home continuously. The driver hooks time the frame-completion
semaphore and the preservation copy separately. The VSYNC interrupt counter
measures cadence independently of both timers. A missed refresh means more
than one VSYNC between consecutive completions. The `PAGE` columns are page
index, mean render, mean wait, mean copy, mean total, elapsed refreshes,
maximum render and maximum refresh interval. Times use microseconds.
Total cadence includes the loop and counter overhead. No serial output or
hashing occurs in the timed loop.

The original demo context (now [Embedded.UI.Cache](../../ui.mod/cache.mod/README.md)) exclusively owns the
Korvo's two RGB565 buffers. The regular path still synchronizes both after
every swap. The original deferred path only applies when one submitted rectangle
exactly matches the page body and there is other damage. It swaps at frame
completion, immediately copies the other regions and remembers the scanout
pointer. Before the next draw, it either replaces the entire stale rectangle
or copies it from the active frame. This saves a 760 × 300 RGB565 copy during
consecutive switches. A subsequent small update can still pay that cost.
Read the rendered pixels before the swap. The released back buffer alone
isn't a current snapshot until repaired. No driver or general UI semantics
change.

The second optimization stores only the Home body as RGB565 runs, with a
24 KiB managed allocation and a 21,092-byte initial payload. The cache key
covers the demo's three device values, animated level and scene selection.
It assumes a fixed theme and layout. It bypasses pressed states, content
focus, overlays and partial paints. A changed key triggers paint and a fresh
encode. An image exceeding the budget falls back to drawing. Setting
`HomeCacheBytes` to zero disables storage. Cache misses can take an extra
refresh. The profile measures steady programmatic switching with unchanged
values, excluding touch acquisition and warmup.

At `-O2` the final run measured the following means in milliseconds.
The original 24-update loop in the same firmware took 23.55 ms to render
and 56.63 ms overall. The continuous profile below starts after warmup.

| Path | Render | Frame wait | Copy | Other submission | Cadence | Missed / switches |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Standard | 23.48 | 19.30 | 11.73 | 1.98 | 56.51 | 24 / 24 |
| Deferred page copy | 23.50 | 7.95 | 1.65 | 2.20 | 35.32 | 6 / 24 |
| Deferred plus Home cache | 20.17 | 4.22 | 1.66 | 2.19 | 28.25 | 0 / 240 |

The two selector rectangles average 30,408 pixels instead of 258,408
pixels for the selectors and body. Without the cache, returning to Home
took 35.89 ms of rendering and missed one refresh every fourth switch.
With 60 Home hits the longest Home render was 22.07 ms. The panel counted
240 refreshes over 6.781 seconds. Its frame-completion wait absorbs the
time left before the swap, so reducing copy or drawing time does not
translate linearly to faster presentation. The first probe of the standard
path measured 22.42 ms waiting and 11.73 ms preserving. Wait times vary
with the point in the refresh cycle when drawing finishes.

The separate verification pass now checks `NavigationSamples` switches
(default 240). All 240 matched the four original full-render hashes above.
The changed-state test adjusts brightness, returns Home, changes the bar
after a swap and restores Day. It checks those frames against forced full
renders, exercising both cache invalidation and the deferred repair path.

#### Shared cache and deferred preservation

The Korvo example now uses [Embedded.UI.Cache](../../ui.mod/cache.mod/README.md)
with one 24 KiB registration and a 100,000-pixel deferral threshold. The
context defers the largest qualifying submitted rectangle independently
of tab layout or cache registration. It checks eligibility once per render.
The ESP32 RGB driver confirms ownership of the two-buffer raster. No other
driver needs to opt in for ordinary cached rendering.

| Shared context at -O2 | Render (ms) | Wait (ms) | Copy (ms) | Cadence (ms) | Missed / switches |
| --- | ---: | ---: | ---: | ---: | ---: |
| Neither option | 22.23 | 20.90 | 11.73 | 56.51 | 24 / 24 |
| Deferred only | 22.28 | 9.49 | 1.56 | 35.32 | 6 / 24 |
| Deferred and cached | 19.21 | 5.50 | 1.57 | 28.25 | 0 / 240 |

The continuous loop took 6,780,614 microseconds over 240 VSYNC intervals.
All 60 Home returns hit the 21,092-byte snapshot. The longest Home render
was 21.52 ms. The independent replay printed `HOME,verified=240` and
`HOME,changes=PASS`. Lights, Heating, Audio and Home retained the original
hashes 3486032602, 1583901419, 4139559533 and 4062444581 respectively.
The steady cadence applies to this warmed workload. Changing the key,
rebuilding a snapshot or restoring a deferred page for a smaller update
can take longer.

#### Changing Home between visits

The benchmark also runs two 240-switch sequences with deferred preservation
enabled. While Audio is still selected, it changes brightness just before
each return to Home. Warmup ends at 10%. The 60 measured visits progress
from 11% to 70%. Home render time includes the ordinary brightness callback,
setting the bar to its settled value, selecting the page and rendering it.
Each sequence visits Lights, Heating, Audio and Home in that order.

| Korvo at -O2 | Home render | Home wait | Home total | Mean across pages | VSYNCs / switches |
| --- | ---: | ---: | ---: | ---: | ---: |
| Unchanged, cached | 21.35 ms | 3.13 ms | 28.10 ms | 28.25 ms | 240 / 240 |
| Changing, cache disabled | 34.32 ms | 18.55 ms | 56.66 ms | 35.32 ms | 300 / 240 |
| Changing, cache enabled | 44.86 ms | 7.93 ms | 56.35 ms | 35.32 ms | 300 / 240 |

Both changing runs needed two refreshes for every Home return and one
for each other switch. Rebuilding the whole snapshot added 10.54 ms to
Home rendering on average. Drawing Home alone already exceeded the 28.25 ms
interval. The 24 KiB cache recorded 60 misses, zero hits and zero overflows.
The last snapshot used 21,044 bytes.

Outside the timing loop, the benchmark records a full-frame hash for each
switch with caching and deferred preservation disabled and a forced full
repaint. It then repeats the sequence with both enabled and normal damage
tracking. All 240 changed-workload frames matched their corresponding
references (`HOME,changing_verified=240`). The unchanged replay also
matched all 240 frames against the original four page hashes.

#### Incremental Home snapshots

With `RunBenchmark` enabled, the example now repeats the changing workload
using [revision-based patches](../../ui.mod/cache.mod/README.md). Each run
uses the same 84-pixel fixed tab height, two PSRAM scanout buffers, deferred
preservation and ESP-IDF `-O2`. Home still changes immediately before the
switch. Its revision encodes the target, animated value, volume, temperature
and preset. The handler patches the Lights caption and the old and new
ends of the solid progress fill. A change to another field declines the
patch. Pressed controls bypass the snapshot.

The first patch run keeps the existing 24 KiB Home budget. The next adds
four 3 KiB entries for the tab buttons as they appear when Home is selected.
Other pages bypass these entries, keeping them ready for a return from
any tab. Set `SelectorCacheBytes` to zero to omit them. These are payload
budgets, excluding fixed registration metadata and the scanout buffers.
In the serial output, `patches`, `hits`, `misses`, `overflows` and `bytes`
refer to the Home body alone. The last field reports final encoded size.

| Configuration | Home render | Home wait | Home copy | Home total | All-page cadence | Missed / 240 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Unchanged, cached | 20.08 ms | 4.30 ms | 1.51 ms | 28.08 ms | 28.25 ms | 0 |
| Changing, uncached | 34.76 ms | 17.98 ms | 1.65 ms | 56.64 ms | 35.32 ms | 60 |
| Changing, rebuild snapshot | 43.89 ms | 8.76 ms | 1.52 ms | 56.34 ms | 35.32 ms | 60 |
| Changing, patch snapshot | 27.57 ms | 25.36 ms | 1.66 ms | 56.66 ms | 35.32 ms | 60 |
| Changing, patch plus selectors | 22.95 ms | 1.51 ms | 1.66 ms | 28.41 ms | 28.25 ms | 0 |

The last run took 6,780,613 microseconds for 240 switches and 240 VSYNCs.
All 60 returns used patches with no overflow. Home peaked at 23.001 ms of
rendering. Its final snapshot used 21,044 bytes. The extra registrations
added about 1.5 ms to each detail page render while keeping them within
one refresh. Rendering alone must leave time for submission and copying.
With 24 KiB, even a 27.57 ms render missed the 28.25 ms boundary.

This is steady programmatic switching after warmup. The roughly 1.5 ms
average wait on Home leaves little margin for input processing or other
application work. Changes requiring a full rebuild can still cost another
refresh. The hash pass runs separately from timing.
The original four page hashes were unchanged. All 240 unchanged frames and
all 240 changing frames passed their respective checks, including the
comparison with forced full redraws at each brightness. The additional
changed-state checks printed `HOME,changes=PASS`.

[Korvo benchmark serial capture](results/korvo_home_incremental_2026-12-12.log)
