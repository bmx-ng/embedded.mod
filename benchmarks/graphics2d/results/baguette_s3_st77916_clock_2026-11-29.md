# Baguette S3 and ST77916 QSPI clock sweep

On this wiring, 13.33 MHz was the highest tested clock that passed every
write and same-speed readback. All tested writes through 80 MHz passed when
checked at 4 MHz. With full-strip staging, raising the clock from 4 to
13.33 MHz saved 91.1 ms per dual-buffer Graphics2D redraw. At 40 MHz the
redraw took 95.7 ms. Doubling again to 80 MHz saved another 3.6 ms.

A full update carries 259,200 bytes. With four data lines the ideal pixel
transfer alone takes 129.6 ms at 4 MHz and 6.48 ms at 80 MHz. The measured
single-buffer time fell by 123.6 ms between those settings, close to the
123.1 ms reduction in wire time. Rendering, conversion and submission still
take substantial time at the highest clock.

## Workloads

Mean milliseconds per frame over twelve updates on the 360×360 RGB565 panel.
Each timing cell gives the single synchronous and dual queued measurements in
that order, with 36 rows per draw buffer. Each presentation includes the final
DMA wait. Readback, panel initialization and setup were outside the timers.
Both modes used internal SRAM. The single and dual configurations use
25,920 and 51,840 draw bytes respectively, in addition to the staging bytes.
All timed loops recorded zero managed arena allocations.

### Full-strip wire staging (25,920 bytes)

| Requested MHz | Graphics2D 1 / 2 | Full UI 1 / 2 | Bar only 1 / 2 | Same-speed workload samples passed |
| ---: | ---: | ---: | ---: | ---: |
| 4.00 | 219.62 / 212.82 | 219.46 / 214.74 | 15.33 / 15.53 | 6/6 |
| 8.00 | 154.56 / 147.71 | 154.10 / 149.83 | 11.32 / 11.44 | 6/6 |
| 8.89 | 148.06 / 141.22 | 147.90 / 143.34 | 10.87 / 11.03 | 6/6 |
| 10.00 | 141.53 / 134.71 | 141.40 / 136.83 | 10.49 / 10.63 | 6/6 |
| 11.43 | 135.02 / 128.22 | 134.91 / 130.32 | 10.09 / 10.24 | 6/6 |
| 13.33 | 128.51 / 121.72 | 128.38 / 123.83 | 9.67 / 9.81 | 6/6 |
| 16.00 | 121.99 / 115.21 | 121.88 / 117.33 | 9.26 / 9.41 | 0/6 |
| 20.00 | 115.49 / 108.71 | 115.38 / 110.83 | 8.86 / 9.01 | 0/6 |
| 26.67 | 109.00 / 102.21 | 108.90 / 104.32 | 8.45 / 8.60 | 0/6 |
| 40.00 | 102.48 / 95.71 | 102.39 / 98.08 | 8.05 / 8.20 | 0/6 |
| 80.00 | 95.98 / 92.15 | 95.87 / 92.30 | 7.62 / 7.79 | 0/6 |

### Default wire staging (4,092 bytes)

| Requested MHz | Graphics2D 1 / 2 | Full UI 1 / 2 | Bar only 1 / 2 | Same-speed workload samples passed |
| ---: | ---: | ---: | ---: | ---: |
| 4.00 | 229.23 / 228.41 | 229.21 / 228.36 | 15.74 / 15.98 | 6/6 |
| 8.00 | 163.74 / 163.39 | 162.84 / 163.83 | 11.68 / 11.89 | 6/6 |
| 8.89 | 156.66 / 157.15 | 157.10 / 157.44 | 11.26 / 11.41 | 6/6 |
| 10.00 | 149.98 / 150.66 | 150.43 / 150.94 | 10.85 / 11.00 | 6/6 |
| 11.43 | 143.36 / 144.18 | 143.79 / 144.46 | 10.44 / 10.59 | 6/6 |
| 13.33 | 136.71 / 137.72 | 137.15 / 138.02 | 10.03 / 10.17 | 6/6 |
| 16.00 | 130.02 / 131.20 | 130.47 / 131.50 | 9.61 / 9.77 | 0/6 |
| 20.00 | 123.39 / 124.76 | 123.87 / 125.07 | 9.21 / 9.35 | 0/6 |
| 26.67 | 116.75 / 118.22 | 117.22 / 118.53 | 8.80 / 8.95 | 0/6 |
| 40.00 | 110.03 / 111.73 | 110.55 / 112.02 | 8.38 / 8.54 | 0/6 |
| 80.00 | 103.44 / 105.28 | 103.93 / 105.58 | 7.97 / 8.13 | 0/6 |

## Panel memory checks

After each workload, the firmware sampled pixels at the requested clock, closed
and reopened the bus at 4 MHz without reinitializing the panel, and repeated
the sample. The expected samples came from the earlier 4 MHz comparison on
this hardware. All 132 slow rereads matched. Each clock in the tables is the
requested frequency. No clock probe or signal-integrity measurement was used.

A separate test wrote three deterministic pseudorandom RGB565 frames at each
clock. It used queued 36-row writes with full-strip staging, then read all
129,600 pixels in row bursts at the requested clock and again at 4 MHz. All
4,276,800 pixels read at 4 MHz matched their generated values. At the write
clock the pattern test recorded zero errors through 13.33 MHz and mismatches
in each frame at 16 MHz and above. Readback uses the driver's single-data-line
read command and eight dummy clocks. These limits describe this board, panel,
wiring and driver configuration.

## Reproducing the sweep

Build `clock_st77916_baguette_s3.bmx` and
`clock_gram_st77916_baguette_s3.bmx` as release builds for `baguette_s3`
with `-heap 204k`. Run them separately. The pattern test intentionally shows
coloured noise. Running the workload sweep last leaves the progress-bar UI on
screen. The panel is connected to CLK 12, IO0–IO3 on 13, 14, 16, 17, CS 15,
and reset 18. The workload log includes total, submit and wait times in
microseconds. A pattern error count of -1 denotes a transport failure.

[Workload measurements](baguette_s3_st77916_clock_2026-11-29.log) · [Full-frame pixel checks](baguette_s3_st77916_clock_pattern_2026-11-29.log)
