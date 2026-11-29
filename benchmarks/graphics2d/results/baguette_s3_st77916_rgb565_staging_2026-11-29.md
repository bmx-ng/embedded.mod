# ST77916 RGB565 staging on Baguette S3

Mean milliseconds per update, each over 12 updates in the existing split-clock
benchmark. The draw buffers were 36 rows tall. Writes used 40 MHz and reads
used 4 MHz on the same open QSPI connection.

| Staging bytes | Draw buffers | Workload | Pack time before → after (ms) | End-to-end before → after (ms) |
| ---: | ---: | --- | ---: | ---: |
| 4,092 | 1 | Graphics2D | 78.84 → 9.46 | 109.99 → 40.02 |
| 4,092 | 1 | Full UI | 78.81 → 9.47 | 110.60 → 40.86 |
| 4,092 | 1 | Bar only | 4.92 → 0.60 | 8.29 → 4.02 |
| 4,092 | 2 | Graphics2D | 78.84 → 9.50 | 110.88 → 42.04 |
| 4,092 | 2 | Full UI | 78.81 → 9.49 | 111.79 → 42.13 |
| 4,092 | 2 | Bar only | 4.92 → 0.60 | 8.58 → 4.30 |
| 25,920 | 1 | Graphics2D | 78.75 → 9.35 | 102.04 → 32.13 |
| 25,920 | 1 | Full UI | 78.74 → 9.36 | 102.81 → 33.09 |
| 25,920 | 1 | Bar only | 4.91 → 0.60 | 8.03 → 3.76 |
| 25,920 | 2 | Graphics2D | 78.75 → 9.38 | 95.40 → 26.20 |
| 25,920 | 2 | Full UI | 78.74 → 9.38 | 97.90 → 28.43 |
| 25,920 | 2 | Bar only | 4.91 → 0.60 | 8.28 → 3.98 |

The pack time includes reading the raster, reversing the bytes of each pixel
and writing the packed wire buffer. Temporary microsecond timers bracketed
just this part of each chunk in TST77916Display.Transfer, before the window
commands. We reset the accumulator at the start of the 12 timed updates,
after the initial UI paint. The totals include final DMA completion. For
end-to-end times we compared the earlier split-clock run and the final
firmware with the staging timers removed. Readback ran outside the timers.

The native packer makes one pass over contiguous rows and respects source
stride for subrectangles. Aligned words carry two pixels each. Misaligned
rows and trailing pixels use byte accesses. This keeps one wire staging copy
and the original allocation sizes, DMA lifetime and pixel order. A prototype
using plain memcpy for aligned four-byte accesses emitted two ROM calls per
pair on this build. The final aligned path loads and stores words directly.

All twelve final workload sample hashes matched. Six full-screen RGB565
patterns gave zero errors across 777,600 pixel comparisons. Each timed loop
reported zero managed arena allocations. The host alignment and stride test
also passed with address and undefined-behavior sanitizers.

[Staging profiles and final run](baguette_s3_st77916_rgb565_staging_2026-11-29.log) · [Previous uninstrumented run](baguette_s3_st77916_split_clock_2026-11-29.log)
