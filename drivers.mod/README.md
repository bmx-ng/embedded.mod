# Embedded device drivers

`Embedded.Drivers.*` contains portable drivers for devices attached to the
shared embedded hardware APIs. A controller driver belongs here when it can use
the same public API and behaviour on Pico, ESP32, nRF52, ESP8266, and future
embedded targets where the hardware and resources permit it. Board profiles
remain target-owned and describe how a particular board wires those devices.

This guide covers the portable driver boundary, supported display controllers,
touch input, and the asset conversion pipeline. For drawing primitives, views,
rotation, presentation strategies, and sprites, see the
[Graphics2D guide](../graphics2d.mod/README.md). For retained layouts, controls,
dashboards, navigation, and touch interaction, see the
[Embedded.UI guide](../ui.mod/README.md).

## Start here

Choose the smallest layer that meets the application's needs:

| Need | Import |
| --- | --- |
| Own a framebuffer and present it to a controller | `Embedded.Drivers.Display` plus one `Embedded.Drivers.Displays.*` module |
| Write to a 16x2 character LCD | [`Embedded.Drivers.Displays.AIP31068`](#aip31068l-character-lcds) |
| Draw shapes, text, images, and sprites | `Embedded.Graphics2D` |
| Build dashboards or interactive controls | `Embedded.UI`, with `Embedded.UI.Interactive` when input is required |
| Receive portable touch events | `Embedded.Drivers.Touch` plus the matching touch controller adapter |

A typical display application performs four steps:

1. configure the I2C, SPI, or QSPI bus and its pins;
2. create and initialize the matching display driver;
3. create a framebuffer and bind it to Graphics2D; and
4. draw and present the complete frame, or use dirty regions when supported.

The application chooses pins and bus speed. A controller name alone does not
identify a complete module: panels using the same controller can differ in
visible dimensions, RAM offsets, component order, inversion, and safe transfer
rate. Begin conservatively and record verified settings in a board profile or
application configuration.

Write-only SPI displays do not need a MISO connection. Pass
`SPIUnavailablePin` on targets that support omitting the receive GPIO.
On ESP32 and nRF52, the fixtures supply a free receive GPIO and leave it
unwired.

Controller families live alongside their drivers in `Embedded.Drivers.Displays`.
JD79660, JD79661 and JD79667 share `Embedded.Drivers.Displays.JD7966x`.
SSD1680 and SSD1683 share `Embedded.Drivers.Displays.SSD168x`.
Applications can continue importing the individual controller modules.

## Driver catalogue

This table covers framebuffer-based displays. For the Waveshare LCD1602,
see [AiP31068L character LCDs](#aip31068l-character-lcds).

| Module | Bus | Preferred framebuffer | Included configuration |
| --- | --- | --- | --- |
| [`Embedded.Drivers.Displays.SSD1306`](#ssd1306-i2c-monochrome-displays) | I2C | Mono1 | Up to 128x64, with a 72x40 OLED preset |
| [`Embedded.Drivers.Displays.SSD1309`](#ssd1309-spi-monochrome-displays) | SPI | Mono1 | Waveshare 1.54-inch 128x64 OLED preset |
| [`Embedded.Drivers.Displays.SSD1315`](#ssd1315-spi-monochrome-displays) | SPI | Mono1 | Waveshare 0.96-inch 128x64 OLED preset |
| [`Embedded.Drivers.Displays.SSD1327`](#ssd1327-spi-greyscale-displays) | SPI | RGB888 | Waveshare 1.32-inch 128x96 OLED preset |
| [`Embedded.Drivers.Displays.SH1107`](#sh1107-spi-monochrome-displays) | SPI | Mono1 | Configurable window and 128x128 preset |
| [`Embedded.Drivers.Displays.SharpMemory`](#sharp-memory-spi-monochrome-lcds) | SPI | Mono1 | Adafruit 2.7-inch 400x240 breakout preset |
| [`Embedded.Drivers.Displays.MAX7219`](#max7219-spi-led-matrices) | SPI | Mono1 | Configurable grids of chained 8x8 LED tiles |
| [`Embedded.Drivers.Displays.CH1116`](#ch1116-spi-monochrome-oleds) | SPI | Mono1 | 128x64 preset |
| [`Embedded.Drivers.Displays.ST7565`](#st7565-and-st7565r-spi-monochrome-lcds) | SPI | Mono1 | Configurable window and GMG12864-06D 128x64 preset |
| [`Embedded.Drivers.Displays.ST7567A`](#st7567a-spi-monochrome-lcds) | SPI | Mono1 | Configurable window and GM12864-01A 128x64 preset |
| [`Embedded.Drivers.Displays.ST7735`](#st7735-spi-colour-displays) | SPI | RGB565 | Configurable window and 128x160 preset |
| [`Embedded.Drivers.Displays.ST7789`](#st7789-spi-colour-displays) | SPI | RGB565 | 240x320 preset and Waveshare 240x280 Touch LCD preset |
| [`Embedded.Drivers.Displays.ST7796`](#st7796-spi-colour-displays) | SPI | RGB565 | Configurable window and 320x480 preset |
| [`Embedded.Drivers.Displays.ST77916`](#st77916-qspi-colour-displays) | QSPI | RGB565 | HD18004C18 360x360 round-panel preset |
| [`Embedded.Drivers.Displays.AXS15231B`](#axs15231b-qspi-colour-lcds) | QSPI | RGB565 | Guition JC3248W535C 320x480 preset |
| [`Embedded.Drivers.Displays.ILI9341`](#ili9341-spi-colour-displays) | SPI | RGB565 | 240x320 panel |
| [`Embedded.Drivers.Displays.GC9A01`](#gc9a01-and-gc9a01a-spi-round-displays) | SPI | RGB565 | Round 240x240 panel preset |
| [`Embedded.Drivers.Displays.GC9D01`](#gc9d01-spi-round-displays) | SPI | RGB565 | Waveshare 0.71-inch round 160x160 panel preset |
| [`Embedded.Drivers.Displays.JD9853`](#jd9853-spi-colour-displays) | SPI | RGB565 | 240x296 panel preset |
| [`Embedded.Drivers.Displays.JD79660`](#jd79660-spi-four-colour-e-paper) | SPI | RGB565 | Waveshare 1.54-inch e-Paper (G) V1 preset |
| [`Embedded.Drivers.Displays.JD79661`](#jd79661-spi-four-colour-e-paper) | SPI | RGB565 | Waveshare 2.9-inch e-Paper Module (G) preset |
| [`Embedded.Drivers.Displays.JD79667`](#jd79667-spi-four-colour-e-paper) | SPI | RGB565 | WeAct Studio 2.9-inch GDEY029F51H preset |
| [`Embedded.Drivers.Displays.SSD1680`](#ssd1680-spi-e-paper) | SPI | Mono1 or RGB565 | WeAct Studio 2.13-inch 250x122 monochrome and three-colour presets |
| [`Embedded.Drivers.Displays.SSD1681`](#ssd1681-spi-three-colour-e-paper) | SPI | RGB565 | Waveshare 1.54-inch e-Paper (B) V2 preset |
| [`Embedded.Drivers.Displays.SSD1683`](#ssd1683-spi-monochrome-e-paper) | SPI | Mono1 | WeAct Studio 4.2-inch 400x300 black and white preset |
| [`Embedded.Drivers.Displays.NV3030B`](#nv3030b-spi-colour-displays) | SPI | RGB565 | Waveshare 1.5-inch rounded 240x280 IPS preset |

All concrete drivers implement `TDisplay`, so Graphics2D and UI code remains
independent of the controller. Controller modules are linked only when imported.

## Display architecture

`Embedded.Drivers.Display` defines the stable raster and presentation boundary:

- `TDisplayBuffer` owns a Mono1, RGB565, or RGB888 raster, or wraps a
  driver-owned external framebuffer without copying it;
- `TDisplay` reports dimensions, preferred format, orientation, capabilities,
  and full or partial presentation operations;
- `PresentPixels` accepts an external raster pointer for renderers which do not
  own the controller driver; and
- `PresentRegions` submits multiple dirty rectangles while allowing a driver
  to preserve an atomic framebuffer transition.

Mono1 rows run top-to-bottom and are most-significant-bit first. RGB565 is
little-endian; RGB888 is red, green, blue. Controller drivers convert this
stable representation to their wire format.

The base layer is useful without Graphics2D: a small status application can own
one buffer, modify its pixels directly, and present it. Higher layers do not
allocate a second framebuffer. Display capabilities distinguish partial
presentation, live scanout buffers, vertical synchronization, true buffer
swapping, discard presentation, accelerated fills, and accelerated blits.

Orientation belongs to the display configuration. `SetOrientation` defines
which physical edge is logical rotation zero; Graphics2D can then apply a
separate relative drawing rotation. Set the same orientation on the touch
device so displayed and reported coordinates agree.

## Display controller drivers

### SSD1306 I2C monochrome displays

`Embedded.Drivers.Displays.SSD1306` uses `Embedded.Hardware.I2C`, presents only
the affected display pages, and supports configurable visible dimensions and
RAM offsets. `Create72x40()` supplies the offsets and analogue settings used by
common EastRising-compatible 0.42-inch OLED modules. The general `Create()`
constructor supports panels up to 128x64.

Initialize and select the I2C controller before creating the driver. The
application remains responsible for SDA/SCL pin routing, bus speed, and the
panel's seven-bit address.

### SSD1309 SPI monochrome displays

`TSSD1309Config.Waveshare128x64()` configures the Waveshare 1.54-inch OLED
for a 128x64 raster with zero RAM offsets, normal output, and a 4 MHz
starting SPI rate. The preset uses the panel settings from the
[Waveshare OLED reference](https://www.waveshare.com/wiki/1.54inch_OLED_Module).
The driver selects page addressing and repacks the shared Mono1 framebuffer
as it transfers affected columns and eight-row pages. A full framebuffer
uses 1,024 bytes. The physical panel determines the colour of lit pixels.

The [static diagnostic](../tests/hardware/display/ssd1309_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/ssd1309_graphics2d_demo.bmx)
target the Waveshare ESP32-P4-NANO. Use the OLED's factory four-wire SPI
setting and connect the signals by label to the Nano's P1 header.

| OLED signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RST | GPIO33 | 24 |

The [shared fixture setup](../tests/hardware/display/ssd1309_p4_nano_setup.bmx)
reserves GPIO23 as the ESP32 SPI receive pin and leaves it unwired.
Build each fixture with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
Check for two complete borders, upright text and marks clipped at
opposite edges. The animation uses partial updates to move a ball inside
a fixed frame.

The white Waveshare 1.54-inch 128x64 module on the ESP32-P4-NANO
(ESP32-P4 rev 3.1) at 4 MHz SPI displayed both complete borders, upright
text, and correctly clipped edge marks. The animation reported 62–63
frames per second over five one-second samples and showed no visible
flicker or trails.

### SSD1315 SPI monochrome displays

`TSSD1315Config.Waveshare128x64()` configures the Waveshare 0.96-inch SSD1315
OLED for a 128x64 raster with zero RAM offsets, normal output, and
4 MHz SPI. Controller settings come from the
[Waveshare OLED reference](https://www.waveshare.com/wiki/0.96inch_OLED_Module).
Each pixel is on or off. The physical panel determines the colour of lit
pixels. A full Mono1 framebuffer uses 1,024 bytes. Partial presentation
updates only the columns and eight-row pages that intersect the supplied
region.

The [static diagnostic](../tests/hardware/display/ssd1315_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/ssd1315_graphics2d_demo.bmx)
target the Waveshare ESP32-P4-NANO. Keep the OLED in its factory SPI mode.

| OLED signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RES | GPIO33 | 24 |

The shared [fixture setup](../tests/hardware/display/ssd1315_p4_nano_setup.bmx)
reserves GPIO23 as the ESP32 SPI receive pin and leaves it unwired. No
backlight connection is needed. Build each fixture with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
Check that the static diagnostic shows both full rectangular borders,
upright text, and two marks clipped at opposite edges. In the animation,
watch the ball move inside the frame while the text and borders stay steady.

The tested Waveshare 0.96-inch SSD1315 module glowed blue across all 64
rows. On the Waveshare ESP32-P4-NANO (ESP32-P4 rev 3.1) at 4 MHz SPI, the
static diagnostic displayed both borders and text. The Graphics2D ball
moved smoothly, and the demo reported 62–63 frames per second over five
one-second samples.

### SSD1327 SPI greyscale displays

`TSSD1327Config.Waveshare128x96()` configures the Waveshare 1.32-inch OLED
Module (SKU 24777) for its 128x96 visible window, zero RAM offsets, normal
output, and a 4 MHz starting SPI rate. Panel settings follow the
[Waveshare OLED reference](https://www.waveshare.com/wiki/1.32inch_OLED_Module).

The driver uses the existing RGB888 drawing format. It quantizes brightness
to 16 levels and sends two pixels per byte over SPI. A full RGB888
framebuffer uses 36,864 bytes and the driver uses a 512-byte transfer
buffer. If a dirty rectangle cuts through a pixel pair, the driver sends
both pixels from the framebuffer so the neighbouring pixel keeps its value.

The [static diagnostic](../tests/hardware/display/ssd1327_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/ssd1327_graphics2d_demo.bmx)
target the Waveshare ESP32-P4-NANO. Keep the OLED in factory four-wire SPI
mode and connect by label to the Nano's P1 header.

| OLED signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RES | GPIO33 | 24 |

The [shared fixture setup](../tests/hardware/display/ssd1327_p4_nano_setup.bmx)
reserves GPIO23 as the ESP32 SPI receive pin and leaves it unwired.
Build each fixture with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
The static pattern should show two borders, upright text, a 16-step ramp
from black on the left to white on the right, paired ticks with the
brighter pixel on the left, and two marks clipped at opposite edges.

The Waveshare 1.32-inch 128x96 SSD1327 on the ESP32-P4-NANO (ESP32-P4
rev 3.1) at 4 MHz SPI displayed the static diagnostic correctly, including
the 16-step greyscale ramp. The Graphics2D animation reported 59–60 frames
per second over five one-second samples while sending partial updates.
The larger, slower ball made its three brightness levels visible in motion.

### ST7735 SPI colour displays

`Embedded.Drivers.Displays.ST7735` drives ST7735-compatible colour TFT panels
through the portable SPI and GPIO APIs. It accepts the shared little-endian
RGB565 framebuffer, sends controller pixels most-significant byte first, and
supports complete or dirty-region presentation without allocating a second
framebuffer. The application owns SPI setup so the same display can share a bus
with other peripherals.

For example, a write-only SPI0 connection on a Pico 2 W can use GP18 for SCK,
GP19 for MOSI, GP17 for chip-select, GP16 for data/command, and GP20 for reset:

| Display signal | Pico 2 W pin in this example |
| --- | --- |
| SCK/CLK | GP18 |
| MOSI/SDA | GP19 |
| CS | GP17 |
| D/C or A0 | GP16 |
| RESET/RES | GP20 |
| MISO | Not connected for display-only use |

Power, ground, and backlight wiring depend on the complete display module and
are not controller GPIO signals.

```blitzmax
Import Embedded.Drivers.Displays.ST7735
Import Embedded.Hardware.SPI
Import Embedded.Graphics2D

Const Controller:Int = SPIController0

' No MISO wire is required by this write-only display.
If Not SPIConfigurePins(Controller, SPIUnavailablePin, 19, 18) Then ..
    RuntimeError "Unable to configure SPI0"
If SPIInit(Controller, 20000000) = 0 Then ..
    RuntimeError "Unable to initialize SPI0"

Local display:TST7735Display = TST7735Display.Create128x160(Controller, ..
    17, 16, 20, False, True)
If Not display Or Not display.Initialize() Then ..
    RuntimeError "Unable to initialize ST7735"

Local frame:TDisplayBuffer = display.CreateBuffer()
SetRenderTarget(frame, display)
SetClsColor 8, 16, 28
Cls
SetColor 255, 210, 40
FillRect 8, 8, 48, 24
Present
```

The final two Boolean arguments select BGR component order and display
inversion. ST7735 modules with the same visible dimensions are sold with
different panel wiring, so these are panel properties rather than assumptions
made by Graphics2D. The example selects RGB ordering and inverted drive, as
required by the tested generic 128x160 module. If red and blue swap places,
check RGB/BGR order. If black and white swap and red appears cyan, check
inversion.

`TST7735Display.Create()` also accepts arbitrary visible width and height,
column and row RAM offsets, component order, inversion, and initial orientation.
This covers smaller ST7735 panels whose visible raster occupies an offset
window in the controller's 132x162 RAM. The common `Create128x160()` helper uses
zero offsets.

Chip-select, data/command, and reset are configured as output GPIOs by
`Initialize()`. Backlight control is deliberately separate: connect a
current-limited module backlight to 3.3 V for always-on use, or control an
appropriate backlight input/transistor through GPIO or PWM.

The [static diagnostic](../tests/hardware/display/st7735_pico2w_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/st7735_graphics2d_demo.bmx)
include wiring for Pico 2 W at 20 MHz and the Pro Micro nRF52840 header
at 8 MHz. The nRF52 build also uses the
[SPI overlay](../tests/hardware/display/st7735_nrf52.overlay).

### ST7789 SPI colour displays

`Embedded.Drivers.Displays.ST7789` supports ST7789-compatible colour panels
through the same RGB565 and dirty-region contracts. `Create240x320()` describes
the controller's native portrait raster; setting display orientation to 90 or
270 degrees exposes a logical 320x240 landscape surface to Graphics2D.

The tested generic eight-pin module uses RGB component order and inverted
display drive:

```blitzmax
Import Embedded.Drivers.Displays.ST7789
Import Embedded.Hardware.SPI

Const Controller:Int = SPIController0
If Not SPIConfigurePins(Controller, SPIUnavailablePin, 19, 18) Then ..
    RuntimeError "Unable to configure SPI0"
If SPIInit(Controller, 12000000) = 0 Then ..
    RuntimeError "Unable to initialize SPI0"

Local display:TST7789Display = TST7789Display.Create240x320(Controller, ..
    17, 16, 20, False, True)
If Not display Or Not display.Initialize() Then ..
    RuntimeError "Unable to initialize ST7789"
```

The SPI controller and every GPIO remain application choices. `Create()` also
accepts smaller visible rasters and controller-RAM offsets for ST7789 modules
whose panels expose only part of the 240x320 address space. A full-size RGB565
framebuffer occupies 153,600 bytes.

The [Pico 2 W animation](../tests/hardware/display/st7789_graphics2d_demo.bmx)
configures orientation 90, producing a logical
320x240 Graphics2D view over the native portrait framebuffer. Its bouncing-ball
animation presents only the old and new sprite rectangles and sustains 49
frames per second on the tested module at 12 MHz SPI.
The [static diagnostic](../tests/hardware/display/st7789_pico2w_bringup.bmx)
shows the same panel in portrait.

#### Waveshare 1.69-inch Touch LCD

`TST7789Config.WaveshareTouch240x280()` describes the LCD on Waveshare's
1.69-inch Touch LCD Module (SKU 27057). Its ST7789V2 uses the same RGB565
transfer path as the ST7789. This panel uses a 20-row RAM offset, RGB
component order, inverted drive, and a 10 MHz starting SPI rate. Pass the
preset to `TST7789Display.CreateFromConfig()`. Its register values follow
the [Waveshare panel reference](https://www.waveshare.com/wiki/1.69inch_Touch_LCD_Module).

The [static diagnostic](../tests/hardware/display/st7789v2_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/st7789v2_graphics2d_demo.bmx)
use this LCD wiring on the ESP32-P4-NANO's P1 header:

| Module signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| LCD_CLK | GPIO20 | 13 |
| LCD_DIN | GPIO21 | 15 |
| LCD_CS | GPIO22 | 16 |
| LCD_DC | GPIO32 | 23 |
| LCD_RST | GPIO33 | 24 |
| LCD_BL | 3V3 | 17 |

The [shared fixture setup](../tests/hardware/display/st7789v2_p4_nano_setup.bmx)
reserves GPIO23 as the SPI receive pin and leaves it unwired. Leave the
four touch signals disconnected for these LCD tests. Build either fixture
with `bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k <fixture.bmx>`.
Expect red, green, blue, and white bands, upright text, a continuous inner
border, and clipped edge marks. The physical rounded corners cut off the
outer border at its corners.

On the Waveshare ESP32-P4-NANO (ESP32-P4 rev 3.1) at 10 MHz SPI, the
static diagnostic showed the expected colours, upright text, a complete
inner border, and correctly clipped edge marks. The Graphics2D animation
passed visual inspection and reported 58–59 frames per second over five
one-second samples while sending partial updates.

### ST7796 SPI colour displays

`Embedded.Drivers.Displays.ST7796` provides the same portable RGB565 and
dirty-region contract for ST7796-compatible 320x480 panels. The SPI controller,
clock and data pins, and all three control pins remain application choices; the
Pico 2 W bring-up test merely uses SPI0 SCK GP18, MOSI GP19, CS GP17, D/C GP16,
and reset GP20 as one known arrangement.

```blitzmax
Import Embedded.Drivers.Displays.ST7796
Import Embedded.Hardware.SPI

Const Controller:Int = SPIController0
If Not SPIConfigurePins(Controller, SPIUnavailablePin, 19, 18) Then ..
    RuntimeError "Unable to configure SPI0"
If SPIInit(Controller, 12000000) = 0 Then ..
    RuntimeError "Unable to initialize SPI0"

Local display:TST7796Display = TST7796Display.Create320x480(Controller, ..
    17, 16, 20, True, True)
If Not display Or Not display.Initialize() Then ..
    RuntimeError "Unable to initialize ST7796"
```

A complete RGB565 framebuffer occupies 307,200 bytes. This is practical on a
Pico 2 for simple applications, but leaves substantially less managed heap than
the 128x160 ST7735. Applications should avoid unnecessary frame-sized images
and use dirty-region presentation where possible. The driver itself allocates
only a small transfer buffer in addition to the application framebuffer.
The final two Boolean values in the example select BGR component order and
inverted display drive, as required by the tested generic eight-pin module;
other ST7796 panels may require different values.

The Pico 2 W examples include a [full-panel diagnostic](../tests/hardware/display/st7796_pico2w_bringup.bmx)
and a [Graphics2D animation](../tests/hardware/display/st7796_graphics2d_demo.bmx).
The animation keeps a complete framebuffer but presents
only the previous and current sprite rectangles, clipping foreground
recomposition to that same area. The tested Pico 2 W and generic eight-pin
panel sustain approximately 46-48 frames per second at 12 MHz with that method.
SPI limits are properties of the complete controller board, wiring, and panel
combination rather than the ST7796 controller alone, so initial bring-up should
use a conservative rate and secure, short connections.

### ILI9341 SPI colour displays

`Embedded.Drivers.Displays.ILI9341` drives the common 240x320 RGB565 panel.
Its constructor accepts the initialized SPI controller, chip-select,
data/command and reset GPIOs, component order, inversion, and initial
orientation. As with the ST drivers, the application owns SPI pin routing and
clock selection, and no MISO connection is required for display-only use.

The driver has been validated on [Pico 2 W](../tests/hardware/display/ili9341_pico2w_bringup.bmx)
and [ESP32-S3](../tests/hardware/display/ili9341_esp32s3_bringup.bmx).
Both diagnostics use 12 MHz SPI, BGR order, and normal output. The
[animation](../tests/hardware/display/ili9341_graphics2d_demo.bmx)
includes both wiring configurations. Modules which
also carry an XPT2046 touch controller or SD-card slot expose those as separate
SPI devices with their own chip-select lines; importing the display driver does
not claim or configure them.

### SH1107 SPI monochrome displays

`Embedded.Drivers.Displays.SH1107` presents Mono1 buffers to SH1107-compatible
panels. `Create128x128()` covers the common full-size OLED, while `Create()`
accepts smaller visible windows and controller-RAM offsets. Reset is optional
when the module does not expose it. Dirty updates are expanded to the
controller's eight-pixel page boundaries.
The [static diagnostic](../tests/hardware/display/sh1107_pico2w_bringup.bmx)
and [animation](../tests/hardware/display/sh1107_graphics2d_demo.bmx)
use 8 MHz SPI on Pico 2 W without a separate reset connection.

### CH1116 SPI monochrome OLEDs

`Embedded.Drivers.Displays.CH1116` provides page-based Mono1 presentation.
The [diagnostic](../tests/hardware/display/ch1116_esp32c6_bringup.bmx)
was built and uploaded on ESP32-C6-N4 at 1 MHz SPI. The available panel exhibited
missing rows even in controller all-pixels-on mode. Visual validation is pending
a replacement panel.

### ST7567A SPI monochrome LCDs

`Embedded.Drivers.Displays.ST7567A` supports page-based Mono1 presentation,
contrast and inversion control. `Create128x64()` uses the four-column RAM offset
and segment mapping verified on the GM12864-01A-style module. The 1 KiB
framebuffer supports full and dirty-region updates. Connect the backlight
according to the module's power and current requirements, independently of SPI.
The optional font ROM is a separate peripheral and is not required to render
Graphics2D bitmap fonts.

The ESP32-C6-N4 [diagnostic](../tests/hardware/display/st7567a_esp32c6_bringup.bmx)
uses 1 MHz SPI. The [bouncing-ball example](../tests/hardware/display/st7567a_graphics2d_demo.bmx)
uses 4 MHz with the same pin constants.

### ST7565 and ST7565R SPI monochrome LCDs

`Embedded.Drivers.Displays.ST7565` supports contrast, inversion, and full or
dirty-region Mono1 presentation. `Create128x64()` uses the scan directions,
zero column offset, and contrast verified on a GMG12864-06D module. Its
framebuffer occupies 1024 bytes. Connect the backlight separately using
appropriate current limiting for the module's LED anode and cathode.
The font ROM is a separate SPI peripheral and is optional when rendering
Graphics2D bitmap fonts.

The ESP32-C6-N4 [diagnostic](../tests/hardware/display/st7565_esp32c6_bringup.bmx)
uses 1 MHz SPI. The [animation](../tests/hardware/display/st7565_graphics2d_demo.bmx)
uses 4 MHz with the same pin constants.

### ST77916 QSPI colour displays

`Embedded.Drivers.Displays.ST77916` separates the panel initialization and
geometry from the controller driver. The HD18004C18 preset is verified on
ESP32-C6-N4 with a 360x360 round panel. Other ST77916 panels may require
different initialization data even at the same resolution.

```blitzmax
Local config:TST77916Config = TST77916Config.HD18004C18()
Local bus:TQSPIBus = QSPIOpen(0, 18, 19, 23, 2, 3, 22, config.recommendedBusHz)
Local display:TST77916Display = TST77916Display.Create(bus, config, 20)
If Not display Or Not display.Initialize() Then RuntimeError "ST77916 setup failed"
```

The shared `TDisplayPanelConfig` holds dimensions, RAM offsets, orientation,
inversion, suggested bus speed and an ordered array of `TDisplayInitCommand`
values. Controller-specific types can extend it. Developers may change a
preset before creating the display or provide a complete custom configuration.

The QSPI transport uses ESP32 hardware SPI or Pico PIO/DMA. The driver
converts RGB565 into wire byte order in bounded strips, so it does not
allocate a second full framebuffer. A 360x360 frame takes 259,200 bytes;
the examples use a 320 KiB managed heap. Colour-band readback and the
Graphics2D animation have been verified on both ESP32-C6-N4 and Pico 2 W.
The four Pico data pins must be consecutive.

| Signal | ESP32-C6-N4 | Pico 2 W |
| --- | --- | --- |
| SCL | GPIO18 | GP14 |
| IO0 | GPIO19 | GP16 |
| IO1 | GPIO23 | GP17 |
| IO2 | GPIO2 | GP18 |
| IO3 | GPIO3 | GP19 |
| CS | GPIO22 | GP15 |
| RST | GPIO20 | GP20 |

The [Baguette S3 diagnostic](../tests/hardware/display/st77916_baguette_s3.bmx)
uses GPIO12 for SCL, GPIO13/14/16/17 for IO0/1/2/3 respectively, GPIO15 for
CS and GPIO18 for RST. With the HD18004C18 panel at 4 MHz, five-row local
buffers produced visible red, green, blue and white bands and repeated RGB565
GRAM readback passes. BL was left unconnected on the tested module.

Power and backlight wiring depend on the module. TE is optional and the
current presentation path does not wait for it.

See the [QSPI bring-up diagnostic](../tests/hardware/display/st77916_qspi_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/st77916_graphics2d_demo.bmx).
The ST77916 `ReadRegister()` method can verify the controller settings
and inspect its display RAM. A repeated missing bit in each QSPI nibble
is a useful indication of a disconnected data line.

### GC9A01 and GC9A01A SPI round displays

`Embedded.Drivers.Displays.GC9A01` accepts RGB565 rasters and dirty regions
with a configurable initialization sequence. `TGC9A01Config.Round240x240()`
supplies the panel geometry, RGB/BGR and scan direction, display inversion
and suggested 16 MHz SPI clock verified on the ESP32-C6-N4. A full
framebuffer uses 115,200 bytes; the examples reserve a 160 KiB managed heap.

| Signal | ESP32-C6-N4 | Pico 2 W |
| --- | --- | --- |
| SCL | GPIO18 | GP18 |
| SDA | GPIO19 | GP19 |
| CS | GPIO22 | GP17 |
| DC | GPIO21 | GP16 |
| RST | GPIO20 | GP20 |

The [static diagnostic](../tests/hardware/display/gc9a01_spi_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/gc9a01_graphics2d_demo.bmx)
have been visually verified on ESP32-C6-N4; Pico hardware validation is
pending.

### GC9D01 SPI round displays

`TGC9D01Config.Waveshare160x160()` configures the Waveshare 0.71-inch
round IPS LCD (SKU 29380) for RGB565, zero RAM offsets, RGB component
order, normal output, and a starting SPI rate of 10 MHz. Its register
settings follow the [Waveshare reference demo](https://docs.waveshare.com/0.71inch_LCD_Module/User-Guide-ESP32).
The caller selects the bus and pins. A full framebuffer uses 51,200 bytes.
Graphics2D draws on a square raster, with only the circular area visible
on the panel.

The [static diagnostic](../tests/hardware/display/gc9d01_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/gc9d01_graphics2d_demo.bmx)
target the Waveshare ESP32-P4-NANO. Connect by label to the Nano's P1
header.

| LCD signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RST | GPIO33 | 24 |
| BL | 3V3 | 17 |

The [shared fixture setup](../tests/hardware/display/gc9d01_p4_nano_setup.bmx)
reserves GPIO23 as the ESP32 SPI receive pin and leaves it unwired.
Build each fixture with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
In the static diagnostic, check that the bars are red, green, blue, and
white from top to bottom, that the text is upright, and that the round
border is centred. Yellow marks at the middle of the left and right
edges should stop at the edge. The animation uses partial updates to move
a ball inside a fixed frame.

On the Waveshare ESP32-P4-NANO (ESP32-P4 rev 3.1) at 10 MHz SPI, the
Waveshare 0.71-inch LCD displayed the expected colours, upright text,
centred ring, and correctly clipped edge marks. The Graphics2D animation
reported 59 frames per second over five one-second samples. The ball
moved smoothly with no visible flicker or trails, and the ring, frame,
and text stayed steady.

### JD9853 SPI colour displays

`Embedded.Drivers.Displays.JD9853` supports the shared panel configuration
API. `TJD9853Config.Panel240x296()` configures the verified 240x296 panel
with a zero RAM offset, normal output, RGB order, and 16 MHz SPI. The
controller has 240x320 display RAM, so other panels may need different
offsets and initialization commands.

A full RGB565 framebuffer uses 142,080 bytes. The examples use a 192 KiB
managed heap and the same SPI wiring as the GC9A01 examples. The rounded
physical corners can clip corner pixels, so inset UI elements for this panel.
The [static diagnostic](../tests/hardware/display/jd9853_spi_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/jd9853_graphics2d_demo.bmx)
have been visually verified on ESP32-C6-N4.

### NV3030B SPI colour displays

`TNV3030BConfig.Waveshare240x280()` describes the Waveshare 1.5-inch rounded
IPS LCD module. Its 240x280 visible raster starts at column 0 and row 20
in the controller's 240x320 RAM. The preset uses RGB order, inverted panel
drive, and a 10 MHz starting SPI rate. The caller selects the bus and pins.
The RGB565 framebuffer needs 134,400 bytes. Panel register values come from
the [Waveshare reference demo](https://www.waveshare.com/wiki/1.5inch_LCD_Module).

The [static diagnostic](../tests/hardware/display/nv3030b_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/nv3030b_graphics2d_demo.bmx)
target the Waveshare ESP32-P4-NANO, using this wiring on the P1 header:

| LCD signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RST | GPIO33 | 24 |
| BL | 3V3 | 17 |

Follow the LCD labels on the module. The ESP32 SPI setup requires a receive
GPIO, so the fixtures reserve GPIO23 (P1 pin 7) and leave it unwired. The
fixtures share their pin constants in
[nv3030b_p4_nano_setup.bmx](../tests/hardware/display/nv3030b_p4_nano_setup.bmx).

Build each fixture with `bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano
-heap-region psram -heap 512k <fixture.bmx>`. Check that the static pattern
shows red, green, blue, and white from top to bottom, two yellow borders,
upright text, and black marks clipped at opposite edges. The outer border
reaches the straight edges and is cut off at the physical rounded corners.
The inner reference border is inset 20 pixels.

On the Waveshare ESP32-P4-NANO (ESP32-P4 rev 3.1) at 10 MHz, the static
diagnostic verified colour order, text orientation, and edge clipping on
the Waveshare 1.5-inch LCD. All four corners of the revised 20-pixel
reference border were visible. The Graphics2D animation ran on the same
setup and reported 58–59 frames per second over five one-second samples
while presenting dirty regions. The ball moved smoothly inside the frame
with no visible tearing or trails.

### JD79660 SPI four-colour e-paper

`TJD79660Config.Waveshare154G()` describes the Waveshare 200x200
1.54-inch e-Paper Module (G), using the V1 panel sequence. Rev2.1 is
the SPI adapter board revision. Waveshare identifies a V2 panel
separately with a V2 mark on the screen.

Draw into a normal RGB565 framebuffer with Graphics2D. The driver maps
colours to the nearest black, white, red or yellow and streams four
pixels per byte. Each presentation turns the panel on, sends the full
image, waits for active-low BUSY to clear, and powers the panel off
into deep sleep. The image remains visible. Dirty regions are combined
into one full refresh. Waveshare quotes roughly 20 seconds for a full
refresh and recommends at least 180 seconds between updates.
See the [Waveshare e-paper manual](https://www.waveshare.com/wiki/1.54inch_e-Paper_Module_(G)_Manual).

The [static diagnostic](../tests/hardware/display/jd79660_p4_nano_bringup.bmx)
targets the ESP32-P4-NANO and refreshes once at 2 MHz SPI. Connect
the adapter board by label to the Nano's P1 header:

| Adapter signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 | 13 |
| DIN | GPIO21 | 15 |
| CS | GPIO22 | 16 |
| DC | GPIO32 | 23 |
| RST | GPIO33 | 24 |
| BUSY | GPIO5 | 11 |

The fixture reserves GPIO23 as the SPI receive pin and leaves it
unwired. Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k <fixture.bmx>`.
The panel may flash during the update. Check the four labelled swatches,
upright text, borders, and clipped edge marks after it settles.
At orientation zero, the diagnostic title marks the logical top edge.
On the tested module, the image is upside down when the printed
“1.54in e-Paper” label is upright below the panel. Use
`config.orientation = DisplayOrientation180` for that mounting.
For a rotated mounting, set `config.orientation` to 90, 180 or 270
degrees before creating the display. All four orientations are 200x200.

The V1 panel with the Rev2.1 adapter was tested on the ESP32-P4-NANO
at 2 MHz SPI. All four labelled swatches matched their ink colours.
The diagnostic completed its refresh and entered deep sleep after
20.6 seconds.

### JD79661 SPI four-colour e-paper

`TJD79661Config.Waveshare29G()` targets the
[Waveshare 2.9-inch e-Paper Module (G)](https://www.waveshare.com/wiki/2.9inch_e-Paper_Module_%28G%29_Manual).
The mechanical drawing on page 4 of the
[panel manual](https://files.waveshare.com/wiki/2.9inch_e-Paper_Module_%28G%29.pdf)
identifies the JD79661. The native raster is 128x296. Bind the display
with `SetRenderTarget(frame, display)` for 296x128 landscape drawing
at the default 90 degrees. Use `DisplayOrientation270` for the opposite mounting.

The preset follows [Waveshare's standard initialization](https://raw.githubusercontent.com/waveshareteam/e-Paper/master/E-paper_Separate_Program/2.9inch_e-Paper_G/RaspberryPi_JetsonNano/c/lib/e-Paper/EPD_2in9g.c).
It waits for BUSY high after reset, powers on and waits another 500 ms
before polling BUSY. Graphics2D draws in RGB565. The driver packs four
pixels per byte for a 9,472-byte transfer. Each presentation triggers
one full refresh, waits for active-low BUSY to clear, powers off and
enters deep sleep. Waveshare quotes 16 seconds for the standard refresh.

The [static diagnostic](../tests/hardware/display/jd79661_p4_nano_bringup.bmx)
uses SPI mode 0 at 2 MHz on the ESP32-P4-NANO with the same P1 wiring
as the 1.54-inch (G) above. Connect VCC to 3V3, GND to GND, CLK to GPIO20,
DIN to GPIO21, CS to GPIO22, DC to GPIO32, RST to GPIO33 and BUSY to
GPIO5. GPIO23 remains unwired. Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k tests/hardware/display/jd79661_p4_nano_bringup.bmx`.
Check for upright text, two complete borders, black, white, yellow and
red swatches in that order and clipped marks at both edges.

The Waveshare 2.9-inch e-Paper Module (G) passed the standard refresh
test on the ESP32-P4-NANO at 2 MHz SPI. At 90 degrees, the 296x128
landscape image was upright, both borders were complete and all four
swatches matched their labels. The full presentation took 16,601 ms
including entry into deep sleep. Fast refresh remains untested.

### JD79667 SPI four-colour e-paper

`TJD79667Config.WeAct29FourColour()` targets the WeAct Studio 2.9-inch
[Good Display GDEY029F51H](https://www.good-display.com/product/464.html).
The native raster is 168x384. Bind the display with
`SetRenderTarget(frame, display)` to draw in 384x168 landscape coordinates
at the preset's default 90 degrees. For the opposite mounting select
`DisplayOrientation270` before creating the display.

The preset uses the [GDEY029F51H register settings](https://raw.githubusercontent.com/ZinggJM/GxEPD2/master/src/epd4c/GxEPD2_290c_GDEY029F51H.cpp).
The driver follows [the panel sequence on page 35](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.9%20Inch%204C/GDEY029F51H.pdf).
It waits for BUSY high after reset, packs RGB565 into 16,128 bytes of
two-bit pixels, loads panel RAM, powers on and triggers one full refresh.
BUSY is active low. The controller powers off and enters deep sleep after
refreshing. Good Display quotes about 20 seconds at 25 °C.

The [one-shot diagnostic](../tests/hardware/display/jd79667_p4_nano_bringup.bmx)
uses 2 MHz SPI on the ESP32-P4-NANO. Connect VCC to 3V3, GND to GND,
SCL to GPIO20, SDA to GPIO21, CS to GPIO22, D/C to GPIO32, RES to
GPIO33 and BUSY to GPIO5. Leave GPIO23 unwired. Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k tests/hardware/display/jd79667_p4_nano_bringup.bmx`.
Check for upright text, two complete borders, black, white, yellow and
red swatches from left to right and clipped marks on both sides.

The WeAct Studio 2.9-inch GDEY029F51H passed this diagnostic on the
ESP32-P4-NANO at 2 MHz SPI. At 90 degrees, the 384x168 landscape image
was upright, all four swatches matched their labels, both borders were
complete and the edge marks clipped correctly. The full presentation
took 16,303 ms including entry into deep sleep.

### SSD1680 SPI e-paper

#### WeAct 2.13-inch black and white

`TSSD1680Config.WeAct213BW()` describes the WeAct Studio 2.13-inch
black and white module. The [panel specification](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.13%20Inch%20Black%26Write/%E8%8B%B1%E7%91%9E%E8%BE%BEYRD0213BBS800F41HP-M7.pdf)
lists 122x250 physical pixels and a 4,000-byte image. Each Mono1 row
uses 16 bytes including six padding bits. The [WeAct header](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.13%20Inch%20Black%26Write/YRD0213BBS800F41HP-M7.h)
specifies RAM byte columns 1 through 16. The preset's eight-pixel column
offset applies to the RAM window and write pointer only. Set `EdgeTest`
to `True` in the diagnostic to check a white frame one pixel inside each
edge against a black background. Bind the display with
`SetRenderTarget(frame, display)` for 250x122 landscape coordinates.
The default is `DisplayOrientation270`. Use `DisplayOrientation90` for the opposite landscape mounting.

The [static diagnostic](../tests/hardware/display/ssd1680_p4_nano_bringup.bmx)
uses the [WeAct 4.2-inch P1 wiring](#ssd1683-spi-monochrome-e-paper)
on the ESP32-P4-NANO at 2 MHz. It performs one full refresh and enters
deep sleep following the [WeAct example](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.13%20Inch%20Black%26Write/YRD0213BBS800F41HP-M7.c).
The default pattern was verified on this panel with complete borders,
upright text, correctly positioned swatches and matching edge markers.

For the [partial refresh counter](../tests/hardware/display/ssd1680_p4_nano_partial.bmx),
use the same build options and wiring. Set `config.partialUpdates = True`
before creating the display. Enable `SetDirtyTracking()` on the bound
framebuffer and call `PresentDirty()` after redrawing the changed area.
The first frame initializes both RAM banks. Subsequent dirty windows
use the preset's floating border and update command `$FF`. Use `Present()`
for a full refresh and `display.DeepSleep()` at the end of the session.

On the ESP32-P4-NANO at 2 MHz, the initial 0 took 1,873 ms. The nine
partial presentations took 638–639 ms each, including SPI transfer,
BUSY wait and reference synchronization. The digits were clear, with a
slight change in black intensity as each digit changed. The counter
entered deep sleep after displaying 9.

Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k tests/hardware/display/ssd1680_p4_nano_bringup.bmx`.

On the WeAct Studio 2.13-inch monochrome module connected to the
ESP32-P4-NANO at 2 MHz, the edge test showed the white frame on all
four sides with a clean black bottom edge. All 4,000 framebuffer bytes
matched the expected pattern. The full presentation took 1,905 ms
including entry into deep sleep.

#### WeAct 2.13-inch black, white and red

`TSSD1680Config.WeAct213BWR()` targets the WeAct Studio 2.13-inch
[E0213A179](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.13%20Inch%20Black%26Write%26Red/%E8%8B%B1%E7%91%9E%E8%BE%BEE0213A179%EF%BC%88BWR%EF%BC%89.pdf)
with 122x250 native pixels and 250x122 landscape drawing coordinates.
The [vendor example](https://github.com/WeActStudio/WeActStudio.EpaperModule/blob/master/Doc/2.13%20Inch%20Black%26Write%26Red/2D13_BWR_122X250_1680_UT%20From%20MCU.c)
uses 13 bytes by 212 rows despite the filename. This preset uses 16 bytes
by 250 rows per plane, RAM byte columns 0 through 15 and source outputs
S8 through S167 selected by command `$21`. The six padding bits are white.

Draw into an RGB565 buffer with Graphics2D. The driver maps each pixel
to the nearest ink and writes black/white RAM (`$24`) and red RAM (`$26`).
Each presentation performs one full refresh and enters deep sleep.
The red plane occupies the bank used for monochrome reference images,
so `Create()` rejects `partialUpdates = True` for this preset.

The [three-colour diagnostic](../tests/hardware/display/ssd1680_bwr_p4_nano_bringup.bmx)
uses the same [P4-NANO wiring](#ssd1683-spi-monochrome-e-paper) and
2 MHz SPI bus as the monochrome module. Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k tests/hardware/display/ssd1680_bwr_p4_nano_bringup.bmx`.
Check the black outer border, red inner border, upright text, black,
white and red swatches from left to right, and the clipped edge marks.

On the WeAct Studio 2.13-inch 250x122 black, white and red module
with the ESP32-P4-NANO at 2 MHz, all three swatches matched, both
borders were complete and the text was upright at the default 270°
orientation. The full presentation took 21.05 seconds including entry
into deep sleep. The test build logged task watchdog warnings during
the BUSY wait. The subsequent polling change has been compiled but
has yet to be verified on the panel.

### SSD1681 SPI three-colour e-paper

`TSSD1681Config.Waveshare154BV2()` describes the Waveshare 1.54-inch
e-Paper Module (B) with a V2 sticker and a 200x200 screen. The
[Waveshare V2 specification](https://files.waveshare.com/upload/9/9e/1.54inch-e-paper-b-v2-specification.pdf)
identifies the SSD1681 controller, and the
[reference driver](https://github.com/waveshareteam/e-Paper/blob/master/RaspberryPi_JetsonNano/c/lib/e-Paper/EPD_1in54b_V2.c)
defines the black and red RAM writes and the full update sequence.

Draw in RGB565 with Graphics2D. The driver maps colours to black, white
or red, sends separate black and red bit planes, waits for active-high
BUSY to clear, and puts the panel in deep sleep. Each presentation
refreshes the entire panel. Dirty regions are combined into one refresh.
The physical image remains visible during sleep.

The [static diagnostic](../tests/hardware/display/ssd1681_p4_nano_bringup.bmx)
uses the same P1 wiring as the four-colour e-paper diagnostic above.
BUSY connects to GPIO5 (pin 11), and GPIO23 is reserved for SPI receive
and left unwired. The diagnostic refreshes once at 2 MHz SPI, then leaves
the panel in deep sleep. Build it with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k <fixture.bmx>`.
Check the three labelled swatches, the text, the two borders, and the
clipped marks when the image settles.

On the ESP32-P4-NANO at 2 MHz SPI, the V2 panel showed the expected
black, white, and red swatches, text, borders, and clipped edge marks.
The diagnostic completed its refresh and entered deep sleep after
22.6 seconds. At orientation zero the image is upside down relative
to the board's printed label. Set `config.orientation = DisplayOrientation180`
before creating the display to align the image with the label.

### SSD1683 SPI monochrome e-paper

`TSSD1683Config.WeAct42BW()` describes the WeAct Studio 4.2-inch
400x300 black and white module. The [E042A87 datasheet](https://raw.githubusercontent.com/WeActStudio/WeActStudio.EpaperModule/master/Doc/4.2%20Inch%20Black%26Write/%E8%8B%B1%E7%91%9E%E8%BE%BEE042A87%EF%BC%88BW%EF%BC%89.pdf)
identifies the controller. The preset follows WeAct's
[reference code](https://raw.githubusercontent.com/WeActStudio/WeActStudio.EpaperModule/master/Doc/4.2%20Inch%20Black%26Write/4D2_BW_400X300_1683_UT%20From%20MCU.c)
for gate direction and border settings. The preset writes rows from 0 to 299
instead of counting down as in the solid-fill example, which mirrored text
vertically on the WeAct panel.

Graphics2D draws directly into a 15,000-byte Mono1 buffer. Each row
contains 50 bytes, most significant bit first, with set bits for white.
By default a presentation resets the controller, writes the full image, waits for
active-high BUSY to clear and puts the panel into deep sleep. Batch
changes before presenting.

For repeated updates, set `config.partialUpdates = True` before creating
the display. Enable `SetDirtyTracking()` after binding the framebuffer.
Draw the initial scene and call `Present()`. Erase and redraw changed
content in the same buffer and call `PresentDirty()`. The driver expands
the bounding rectangle to whole bytes and refreshes once using the built-in
waveform. It synchronizes both controller RAM banks after each update.
The first presentation, a full-screen request or a retry after a transfer
failure uses a full refresh. Use `Present()` to clear accumulated ghosting.
Call `display.DeepSleep()` when finished. The next presentation rebuilds
the reference with a full refresh.

The [counter test](../tests/hardware/display/ssd1683_p4_nano_partial.bmx)
uses the same wiring and build options as the static diagnostic. On the
ESP32-P4-NANO, the initial 0 took 4,987 ms and digits 1 through 9 took
676–684 ms each at 2 MHz. These times include SPI transfers and the BUSY
wait. On the WeAct Studio 4.2-inch 400x300 monochrome module, each new
digit was clear with no visible ghosting or other obvious artifacts across
the nine partial updates. The test leaves 9 visible and requests deep sleep.

The [one-shot diagnostic](../tests/hardware/display/ssd1683_p4_nano_bringup.bmx)
uses the ESP32-P4-NANO P1 header at 2 MHz SPI, mode 0.

| WeAct | Nano | P1 pin |
| --- | --- | --- |
| BUSY | GPIO5 | 11 |
| RES | GPIO33 | 24 |
| D/C | GPIO32 | 23 |
| CS | GPIO22 | 16 |
| SCL (clock) | GPIO20 | 13 |
| SDA (MOSI) | GPIO21 | 15 |
| GND | GND | 6 |
| VCC | 3V3 | 1 |

Leave GPIO23 unwired. The SPI setup reserves it for receive.
Build with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k tests/hardware/display/ssd1683_p4_nano_bringup.bmx`.
After the refresh, check the TOP label, black swatch on the left,
white swatch on the right, two borders, fine stripes and clipped edge marks.

The WeAct Studio 4.2-inch 400x300 black and white module passed this
diagnostic on the ESP32-P4-NANO with the P1 wiring above at 2 MHz SPI.
At orientation zero, the text was upright and TOP matched the factory
image's top edge. Both swatches, borders, stripes and edge marks appeared
as expected. The full presentation, including setup and entry into deep
sleep, took 4,951 ms.

### AXS15231B QSPI colour LCDs

`TAXS15231BConfig.JC3248W535C()` describes the Guition JC3248W535C
integrated 320x480 LCD. The ESP32-S3 board reports 16 MiB of quad flash
and 8 MiB of PSRAM, which match the `esp32s3_n16r8` build profile.
The [colour-bar fixture](../tests/hardware/display/axs15231b_jc3248w535c_bringup.bmx)
uses the internal pins below and enables the backlight once the first
frame has been sent. USB is the only external connection needed.

| Signal | GPIO |
| --- | --- |
| QSPI CLK | 47 |
| QSPI IO0–IO3 | 21, 48, 40, 39 |
| QSPI CS | 45 |
| Backlight (active high) | 1 |

Use a PSRAM heap for the 307,200-byte RGB565 frame. Build the fixture with
`bmk makeapp -r -l esp32 -board esp32s3_n16r8 -heap-region psram -heap 512k <fixture.bmx>`.
It uses 10 MHz QSPI and shows labelled red, green, blue, white and black
bands with a border and clipped edge marks. The driver sends a full
frame as consecutive strips from row zero, following the
[AXS15231B QSPI refresh requirements](https://components.espressif.com/components/espressif/esp_lcd_axs15231b/versions/2.1.1~1/readme).
The labelled colours, orientation and complete borders were visually
confirmed on the JC3248W535C at 10 MHz.
On the same unit, a direct QSPI window test requested a 32x24 patch at
(144, 216) using CASET and RASET followed by RAMWR. The patch appeared
at the top-left corner, confirming that the window origin was ignored.

The [Graphics2D animation](../tests/hardware/display/axs15231b_graphics2d_demo.bmx)
sends a complete frame each time the ball moves. Build it with
`bmk makeapp -r -l esp32 -board esp32s3_n16r8 -heap-region sram -heap 64k <fixture.bmx>`.
It retains the border and text in a PSRAM framebuffer, redrawing only
the old and new positions of the ball. The framebuffer uses wire-order
RGB565BE, so the driver can copy strips into the two 3,840-byte DMA
buffers without swapping bytes. Every presentation still sends all 480
rows in order. At 10 MHz on the JC3248W535C, the original synchronous
demo reported 5.7 fps, queued strips reported 9.1 fps, and the retained
RGB565BE scene reported 14.7–14.8 fps.
Both fixtures leave the touch controller idle.

### MAX7219 SPI LED matrices

Each MAX7219 drives one 8x8 LED tile. `TMAX7219Config.Grid(4, 1)`
creates a 32x8 strip. For a different panel use the number of tile
columns and rows, so `Grid(8, 2)` describes a 64x16 matrix. The
`tiles` array follows the electrical chain from DIN outward. Each tile
has its own raster column, row, axis swap, and digit and segment reversal
settings, so a serpentine layout or a tile rotated on the PCB can be
mapped without changing the driver.

Use a Mono1 framebuffer with Graphics2D. `SetIntensity(0..15)` controls
brightness across the chain. The fixtures start at intensity 0, the
lowest lit setting. The chip scans the LEDs continuously after each
presentation.

The [static diagnostic](../tests/hardware/display/max7219_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/max7219_graphics2d_demo.bmx)
use the ESP32-P4-NANO at 250 kHz SPI. With the tested 32x8 strip upright,
DIN enters the rightmost tile. The fixture maps the electrical chain
right to left, keeping the default digit and segment wiring per tile.
Power the matrix from a regulated
5 V supply sized for the modules and tie its ground to the Nano ground.
A 5 V-powered 74AHCT125 or equivalent shifts all three signals, as the
[MAX7219 datasheet](https://www.analog.com/media/en/technical-documentation/data-sheets/MAX7219-MAX7221.pdf)
requires at least 3.5 V for a logic high. Connect at the DIN end.

| Matrix input | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | Regulated 5 V supply | — |
| GND | Common ground | 6 |
| CLK | GPIO20 via level shifter | 13 |
| DIN | GPIO21 via level shifter | 15 |
| CS / LOAD | GPIO22 via level shifter | 16 |

GPIO23 is reserved for SPI receive and left unwired. Build either fixture
with `bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
The static pattern shows one digit per tile, a short top-left mark, and
an underline across the strip. The animation moves a square across the
tile seams inside a fixed frame, with one vertical step for every three
horizontal steps.

The static pattern and horizontal animation were visually verified on
the four-tile 32x8 strip with the ESP32-P4-NANO at 250 kHz. During that
bench check, the Nano's 3.3 V pin powered the strip and the GPIOs
connected directly to its inputs.
That supply is below the MAX7219's rated range. Use the 5 V supply and
level shifting above for a configuration within the datasheet limits.

### SHARP Memory SPI monochrome LCDs

`TSharpMemoryConfig.Adafruit400x240()` describes the
[Adafruit 2.7-inch 400x240 SHARP Memory Display breakout (4694)](https://www.adafruit.com/product/4694)
with an LS027B7DH01 panel. It is a reflective black-on-grey LCD, with a
12,000-byte Mono1 framebuffer. The panel retains its pixel data as long as
it is powered. The SPI protocol can replace individual rows, so a dirty
region sends the complete framebuffer rows that intersect it. Submitting
regions together with `PresentRegions()` sends each affected row once under one
chip-select assertion. This also applies to Graphics2D's `PresentDirty()`.

A partial Graphics2D or UI context can instead reconstruct complete rows in a
reusable Mono1 strip. For example, `TPartial2DRenderer.Create(display, 12)`
uses 600 bytes for drawing on this panel. Both paths use the driver's 1,024-byte
transfer buffer. The driver accepts synchronous row-local submissions only
at x=0 and the full physical width. The partial renderer automatically expands
logical damage to satisfy this requirement after mapping display orientation.

Use `Embedded.Drivers.Displays.SharpMemory` with an initialized SPI
controller at 1 MHz. The driver uses mode 0 and drives CS active high.
The panel's serial VCOM bit changes every 500 ms when a presentation or
`ServiceVCOM()` is due. While the panel is powered, call `ServiceVCOM()`
at least every 100 ms when updates are idle. This keeps the polarity
alternating without redrawing the image. Keep the breakout in its default
serial inversion mode, with EXTMODE and EXTCOMIN unwired. DISP stays high
on the breakout and `SetEnabled` returns false.

The [static diagnostic](../tests/hardware/display/sharpmemory_p4_nano_bringup.bmx)
and [Graphics2D animation](../tests/hardware/display/sharpmemory_graphics2d_demo.bmx)
use this Waveshare ESP32-P4-NANO P1 wiring:

| Adafruit breakout | Nano signal | P1 pin |
| --- | --- | --- |
| VIN | 3V3 | 1 |
| GND | GND | 6 |
| CLK | GPIO20 (SPI clock) | 13 |
| DI | GPIO21 (SPI transmit) | 15 |
| CS | GPIO22 (active high) | 16 |

GPIO23 is reserved for SPI receive and left unwired. Build either example
with `bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
Check the upright TOP marker, two complete borders, clipped edge marks,
and alternating one-pixel lines in the static diagnostic. The animation
moves a ball inside a stationary frame using dirty-row updates paced at
60 fps. The frame interval includes the SPI transfer and a short wait
that lets the ESP32 idle task run. The upper-right counter shows the
measured frame rate, sampled once a second.

The static diagnostic was visually verified on the Adafruit 4694 with
the wiring above at 1 MHz SPI.

### AiP31068L character LCDs

The [Waveshare LCD1602 I2C Module (Blue)](https://www.waveshare.com/wiki/LCD1602_I2C_Module_%28Blue%29)
has 16 columns and two rows. The AiP31068L renders characters using its
built-in font. Import `Embedded.Drivers.Displays.AIP31068` to write text
at seven-bit address `$3e`. `WriteAt(column, row, text)` clips at the end
of the row, and `WriteRow(row, text)` also pads short text with spaces.
Row and column numbers start at zero. Use printable ASCII; other
characters are replaced with question marks.

The adjustable version has a separate SN3193 controller at seven-bit
address `$6b`. Import `Embedded.Drivers.Backlight.SN3193` and select
output 1. `SetBrightness()` accepts a PWM duty cycle from 0 to 100
percent. Text and brightness can be updated independently.

The [LCD1602 diagnostic](../tests/hardware/display/aip31068_p4_nano_bringup.bmx)
uses this wiring on the Waveshare ESP32-P4-NANO's P1 header:

| LCD signal | Nano signal | P1 pin |
| --- | --- | --- |
| VCC | 3V3 | 1 |
| GND | GND | 6 |
| SDA | GPIO7 | 3 |
| SCL | GPIO8 | 5 |

The fixture uses the same I2C bus as the Nano's onboard audio codec,
with its existing pull-ups, at 100 kHz. Build it with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano <fixture.bmx>`.
Check for `0123456789ABCDEF` on row one and changing brightness on row
two. The backlight should dim and brighten as the percentage changes.
On the ESP32-P4-NANO at 100 kHz I2C, both text rows rendered correctly
and the backlight visibly dimmed and brightened between 20% and 100%
PWM duty cycle.

## Touch input

`Embedded.Drivers.Touch` is the controller-neutral touch boundary. A
`TTouchDevice` supplies a fixed snapshot of contact ids and display-pixel
coordinates. Calling `StartEvents` makes the shared polling layer emit the
standard `BRL.Event` values `EVENT_TOUCHDOWN`, `EVENT_TOUCHMOVE`, and
`EVENT_TOUCHUP`.

Touch events follow the same convention as desktop BlitzMax backends:

- `event.source` is the `TTouchDevice`;
- `event.data` is the stable contact/finger id; and
- `event.x` and `event.y` are normalized to `0..10000` across the associated
  display rather than being controller-specific raw coordinates.

`TTouchDevice.SetOrientation` applies the same quarter-turn convention as
`TDisplay.SetOrientation`. A project using portrait, upside-down, or runtime
auto-rotation should set both devices to the same orientation.

The shared layer tracks contact transitions without per-poll allocation.
Concrete controller modules only read the hardware and expose the current
contact snapshot, so future Pico and ESP32 adapters can share identical event
semantics.

### CST816S and CST816T

`Embedded.Drivers.Touch.CST816` uses portable I2C and GPIO for a single
contact. The application supplies an initialized I2C bus, reset and
interrupt GPIOs, and the native display dimensions. The default
seven-bit address is `$15`. The driver identifies CST816S (`$B4`) or
CST816T (`$B5`) at reset and uses the active-low interrupt to read new
reports. Call `StartEvents()` and then `PollSystem()` frequently to receive
standard touch events. Set the touch orientation to match the display.

For the Waveshare 1.69-inch Touch LCD on the ESP32-P4-NANO, leave the LCD
wiring in place and add these four connections on P1. The touch and LCD
share power and ground on the module.

| Module signal | Nano signal | P1 pin |
| --- | --- | --- |
| TP_SDA | GPIO7 | 3 |
| TP_SCL | GPIO8 | 5 |
| TP_RST | GPIO4 | 12 |
| TP_IRQ | GPIO5 | 11 |

The [touch diagnostic](../tests/hardware/display/cst816_p4_nano_bringup.bmx)
uses the Nano's shared audio I2C bus at 100 kHz and prints the detected
chip ID and firmware revision. Tap the targets across the screen, then
drag and lift. The program draws the touch path and logs down, move and
up events. Build it with
`bmk makeapp -r -l esp32 -board waveshare_esp32_p4_nano -heap-region psram -heap 512k <fixture.bmx>`.
On the Waveshare 1.69-inch Touch LCD used for this test, the controller
identified itself as CST816T (`$B5`), firmware revision 1. The
ESP32-P4-NANO read it at 100 kHz and logged touch down, move, and up
events. The marks and drag trail aligned with contact positions in
portrait orientation. The 20 ms transfer timeout spans the Nano's 10 ms
scheduler tick. The portable driver also builds for Pico 2 W.

### AXS15231B capacitive touch

`Embedded.Drivers.Touch.AXS15231B` polls a single contact over portable
I2C at seven-bit address `$3b`. It uses a command write followed by a
separate read, as in [Espressif's AXS15231B driver](https://github.com/espressif/esp-iot-solution/blob/master/components/display/lcd/esp_lcd_axs15231b/esp_lcd_axs15231b.c).
Pass the native display dimensions when creating the device and match
its event orientation to the display. Call `StartEvents()` and
`PollSystem()` to receive standard touch events.

The [JC3248W535C touch diagnostic](../tests/hardware/display/axs15231b_jc3248w535c_touch.bmx)
uses the board's internal SDA on GPIO4 and SCL on GPIO8 at 400 kHz.
It polls without using a reset or interrupt GPIO. Build it with the
same board and internal SRAM heap options as the AXS15231B animation.
Tap the targets and then drag. The diagnostic marks the path in yellow,
rings the release point in green, and logs down and up coordinates over
USB.

On the tested JC3248W535C (ESP32-S3 with 16 MiB flash and 8 MiB PSRAM),
the controller responded at `$3b` at 400 kHz. In the default 320x480
portrait orientation, the marks aligned with finger touches using the
reported X and Y coordinates directly.

### GT1151

Touch controller adapters whose SDK or bus integration is target-specific live
in the target repository. For example, `ESP32.Drivers.Touch.GT1151` implements
this contract for supported ESP32 RGB display boards.

## Assets and conversion tools

Display assets are converted on the desktop and embedded as compact,
validated data. Firmware does not link PNG, JPEG, SVG, BDF, or other desktop
decoders.

| Tool | Input | Output | Runtime module |
| --- | --- | --- | --- |
| `tools/image2embedded.bmx` | Images supported by `image.mod` | EBI1 image | `Embedded.Drivers.Display.Image` |
| `tools/spriteatlas.bmx` | Named image frames | Atlas PNG and BlitzMax metadata | `Embedded.Graphics2D.Sprite` |
| `tools/bdf2embeddedfont.bmx` | BDF bitmap font | EBF1 font | `Embedded.Drivers.Display.Font` |

### Images and bitmaps

`Embedded.Drivers.Display.Image` loads the compact EBI1 format from persistent
firmware memory. An EBI1 image contains raw Mono1, RGB565, RGB888, or packed
1-, 2-, 4-, or 8-bit indexed pixels and an optional one-bit transparency mask.
Indexed palettes contain only the colours actually used and retain exact
24-bit RGB values. The header, palette indices, and every data range are
validated when `TEmbeddedImage.Create` is called. Drawing thereafter is
allocation-free: indexed pixels are expanded individually while rendering,
never into a full-size temporary bitmap. Drawing supports clipping, colour
tinting, pixel-format conversion, unscaled source regions, deterministic
nearest-neighbour scaling, horizontal and vertical flips, 0..255 opacity, and
source colour-key transparency. Existing one-bit masks and colour keys may be
used together; either can suppress a pixel. Opacity uses straight source-over
blending against the current framebuffer.

RGB565 and RGB888 images drawn to RGB565 targets use a shared native raster
path for copies, format conversion, clipping, nearest-neighbour scaling,
mirroring, tinting, and exact 0..255 opacity blending. A display adapter may
register a hardware implementation for compatible operations; unsupported
memory layouts and scale ratios, masks, and colour keys fall back automatically
without changing drawing semantics. Applications can inspect
`DisplayCapabilityAcceleratedBlit`, but use the same `DrawImage` and
`DrawImageRect` calls on accelerated and software targets.

The desktop converter in `tools/image2embedded.bmx` uses the normal BlitzMax
`image.mod` loaders. It accepts PNG, JPEG, BMP, GIF, TGA, PNM, QOI, WebP, TIFF,
and SVG inputs. Build it once with the desktop SDK, then select the smallest
format suitable for the target display:

```sh
bmk makeapp -r -o image2embedded tools/image2embedded.bmx
image2embedded icon.svg icon.ebi --format mono1 --mask auto
image2embedded splash.png splash.ebi --format rgb565 --mask auto
image2embedded sprites.png sprites.ebi --format auto --mask auto
image2embedded ui-icons.png ui-icons.ebi --format indexed4 --mask auto
image2embedded panel.png panel.ebi --format indexed4 --compression rle
```

`--threshold` controls monochrome conversion, `--alpha-threshold` controls the
one-bit transparency decision, and `--mask auto|always|none` controls whether a
mask is emitted. `auto` only adds one when the source contains transparency.
The `auto` pixel format chooses the smallest exact indexed representation for
images containing no more than 256 colours, otherwise it falls back to RGB565.
An explicit indexed format requires the source to fit its 2-, 4-, 16-, or
256-colour capacity and reports an error rather than silently quantising it.
`--compression auto|none|rle` controls indexed row compression. The default
`auto` writes RLE only when its row table and runs are smaller than the packed
pixels. Each compressed row has an independent validated offset, and every run
stores a length from 1 through 256 plus one palette index. Clipping, scaling,
and mirroring traverse those runs directly without an expanded row buffer.
RLE is deliberately unavailable for Mono1, RGB565, and RGB888: their packed or
native representation remains more predictable for arbitrary photographic
data.
RGB565 is little-endian and is generally the compact photographic choice;
RGB888 avoids colour quantisation. No decoder or source image library is linked
into the firmware.

Embed the converted asset and draw it through either `TEmbeddedImage` directly
or `Embedded.Graphics2D`:

```blitzmax
Incbin "icon.ebi"

Local icon:TEmbeddedImage = TEmbeddedImage.Create(IncbinPtr("icon.ebi"), ..
    IncbinLen("icon.ebi"))
SetRenderTarget frame, display
SetColor 255, 255, 255
DrawImage icon, 2, 2
DrawImageRect icon, 24, 2, 32, 32
DrawImage icon, 60, 2, ImageFlipX
DrawImageRect icon, 92, 2, 32, 32, ImageFlipY, 128
' Magenta source pixels are transparent; the key is tested before SetColor tinting.
DrawImage icon, 128, 2, 0, 255, $ff00ff
Present
```

`ImageFlipX` and `ImageFlipY` can be combined with `|`. Omitting the final
arguments preserves the original opaque draw fast path, including direct row
copies when the source and destination pixel formats match. Blended draws read
the existing destination pixel and are consequently more expensive; opacity
zero returns without touching the framebuffer.

Image pixels live in flash through `Incbin`; only the display framebuffer uses
RAM. Applications only pay for assets and the image module when they import it.

### Sprite sheets and animation

`Embedded.Graphics2D.Sprite` treats frames as lightweight views into one
`TEmbeddedImage`. A regular grid is enough for conventional sprite strips:

```blitzmax
Import Embedded.Graphics2D.Sprite

Incbin "runner.ebi"

Local pixels:TEmbeddedImage = TEmbeddedImage.Create(IncbinPtr("runner.ebi"), ..
    IncbinLen("runner.ebi"))
Local sheet:TEmbeddedSpriteSheet = TEmbeddedSpriteSheet.CreateGrid(pixels, 16, 16)
Local run:TEmbeddedSpriteAnimation = TEmbeddedSpriteAnimation.CreateRange(sheet, 0, 6, 80)
Local player:TEmbeddedSpritePlayer = TEmbeddedSpritePlayer.Create(run)

' Supply elapsed milliseconds from the application clock each update.
player.Advance(deltaMilliseconds)
player.Draw(Null, 64, 32)
```

Passing `Null` uses the module-level `Embedded.Graphics2D` context; libraries
with their own context can pass it explicitly. Coordinates identify a frame's
handle, matching the familiar image convention. Grid sheets support a first
cell, cell count, outer margin, inter-cell spacing, and a common handle.

Arbitrary sheets use `TEmbeddedSpriteFrame` rectangles. Each rectangle may
retain an offset within a larger logical canvas, so an offline atlas builder can
remove transparent borders without making an animation jump. Animation
definitions contain immutable frame order and positive per-frame durations.
Players contain only their independent clock, loop/one-shot state, and playback
flags; many actors can therefore share the same sheet and animation. Advancing
and drawing an existing player allocate no memory.

Sprite pixels retain every EBI1 facility: exact indexed palettes, optional row
RLE, transparency masks, colour keys, tinting, opacity, clipping and mirroring.
Rectangle packing belongs in the desktop conversion tool rather than firmware;
the embedded runtime only consumes the resulting frame rectangles.

The desktop `tools/spriteatlas.bmx` utility uses `BRL.RectPacker` to build one
deterministic atlas page from separately named source images. For example:

```sh
spriteatlas assets/runner --symbol Runner --page-size 256 --padding 1 \
    --animation run=run0:80,run1:80,run2:80 \
    idle=art/idle.png run0=art/run0.png run1=art/run1.png run2=art/run2.png

image2embedded assets/runner.png assets/runner.ebi \
    --format auto --mask auto --alpha-threshold 1
```

The first command writes `runner.png` and `runner.bmx`. The PNG is an
inspectable intermediate; the ordinary image converter remains the only EBI1
writer and therefore retains its exact palette, mask, and compression rules.
Use the alpha-threshold printed by `spriteatlas` in the second command so
trimming and the final one-bit visibility mask agree.

The generated metadata is included by the application. Its dependencies and
embedded data are declared explicitly so `bmk` can discover them before the
embedded compiler pass:

```blitzmax
Import Embedded.Graphics2D.Sprite
Incbin "assets/runner.ebi"
Include "assets/runner.bmx"

Local sheet:TEmbeddedSpriteSheet = RunnerSpriteSheet()
Local run:TEmbeddedSpriteAnimation = RunnerRunAnimation()
Local player:TEmbeddedSpritePlayer = TEmbeddedSpritePlayer.Create(run)
```

Frame constants such as `RunnerFrameIdle` are emitted in command-line order.
The packer never rotates frames. Transparent borders are trimmed by default,
but their offsets and original canvas dimensions are retained, preventing
visible animation jitter. Fully transparent frames use a masked 1x1 placeholder.
`--trim false` preserves every source pixel. An atlas that cannot fit the one
configured page fails rather than silently dropping a frame; increase
`--page-size` or divide unrelated assets into separate atlases.

### Bitmap fonts and text

`Embedded.Drivers.Display.Font` renders compact, Unicode-addressed bitmap fonts
into any `TDisplayBuffer`. Rendering and measurement perform no allocation, and
integer pixel scaling reuses the original glyph data. Text coordinates specify
the top-left of the first line rather than a controller-specific baseline.

The bundled bitmap-font catalogue contains only fonts with clear
redistribution-friendly licences. Every face or size is an independently
imported module and carries its upstream licence as `FONT-LICENSE.txt`:

| Family | Native faces | Glyph coverage | Font licence |
| --- | --- | ---: | --- |
| ANAKRON | 8x12 | 2,006 | SIL OFL 1.1 |
| Cozette | 6x13 | 6,046 | MIT |
| Scientifica | 11-pixel regular, bold, and italic | 981-1,082 | SIL OFL 1.1 |
| Spleen | 5x8, 6x12, 8x16, 12x24, 16x32, and 32x64 | 472-1,004 | BSD 2-Clause |
| Tamzen | 5x9, 6x12, 7x13, 7x14, 8x15, 8x16, and 10x20; regular and bold | 189-190 | permissive Tamzen/Tamsyn licence |
| Terminus | 6x12 through 16x32; regular and bold except 6x12 | 1,356 | SIL OFL 1.1 |

Module names reflect family, weight, and native size. For example,
`Embedded.Drivers.Display.Fonts.Cozette.Regular6x13` exposes
`Cozette6x13Font()`, while
`Embedded.Drivers.Display.Fonts.Terminus.Bold12x24` exposes
`Terminus12x24BoldFont()`.

The complete Spleen bitmap family is grouped below
`Embedded.Drivers.Display.Fonts.Spleen`:

| Module suffix | Native cell | Glyphs | EBF1 data |
| --- | ---: | ---: | ---: |
| `Size5x8` | 5x8 | 472 | 11,360 bytes |
| `Size6x12` | 6x12 | 548 | 15,376 bytes |
| `Size8x16` | 8x16 | 1,004 | 32,160 bytes |
| `Size12x24` | 12x24 | 975 | 62,432 bytes |
| `Size16x32` | 16x32 | 1,004 | 80,352 bytes |
| `Size32x64` | 32x64 | 1,004 | 273,120 bytes |

For example, importing `Embedded.Drivers.Display.Fonts.Spleen.Size8x16`
exposes `Spleen8x16Font()`. Only that module's EBF1 data is linked;
applications which do not import a size pay no flash cost for it. Use the
native size where possible. The renderer can still apply exact integer
enlargement when useful.

The desktop tool `tools/bdf2embeddedfont.bmx` converts BDF sources to the EBF1
format used by `TBitmapFont`. It can retain hexadecimal ranges, the characters
in literal text, or every character occurring in a UTF-8 text/resource file:

```sh
bdf2embeddedfont input.bdf output.ebf --ranges 0020-007e,00a0-00ff
bdf2embeddedfont input.bdf output.ebf --chars "Temperature: 0123456789.C"
bdf2embeddedfont input.bdf output.ebf --chars-file application-text.txt
bdf2embeddedfont input.bdf output.ebf --chars "0123456789" --fallback 003f
```

Selection options may be repeated and combined. With no selection the complete
BDF is emitted. The font's default glyph is always retained. Use `--fallback`
to select a different replacement such as `003f` (`?`) when the BDF default is
blank. The older positional range-list syntax remains supported.

For a repeatable application build, put its font requirements in a manifest:

```ini
# font-subset.manifest
ranges=0030-0039,002e-002f
chars=Temperature: °C
fallback=003f
chars-file=text/en.txt
chars-file=text/sensor-labels.txt
```

Entries may be repeated. Character-file paths are resolved relative to the
manifest, making it safe to invoke the tool from another directory. Generate or
refresh the resource with:

```sh
bdf2embeddedfont input.bdf app-font.ebf --manifest font-subset.manifest --if-needed
```

`--if-needed` leaves an existing output untouched when it is at least as new as
the BDF, manifest, and every referenced character file. This makes the command
suitable for an application build step without forcing the font module to be
rebuilt every time. Fixed labels belong in `chars` or a character file; ranges
should be reserved for genuinely dynamic values such as numbers or user input.

Font modules should retain the upstream font copyright and licence beside the
generated data. The converter does not change or replace the font's licence.

## Related guides

- [Embedded.Graphics2D](../graphics2d.mod/README.md) documents the complete
  drawing API, fonts, images, sprites, views, rotation, dirty presentation, and
  performance guidance.
- [Embedded.UI](../ui.mod/README.md) documents display-only dashboards,
  retained layout, controls, navigation, notifications, themes, and optional
  interaction.
- The [embedded module overview](../README.md) explains the portable-versus-
  target-specific boundary and links to the hardware buses used by drivers.

External libraries such as LVGL or U8g2 can still be adapted above `TDisplay`
and the portable I2C/SPI APIs. They are optional alternatives, not required by
the built-in Graphics2D and UI layers.
