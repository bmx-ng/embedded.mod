# Embedded.UI.Icons

The optional font contains twelve 24 × 24 pixel masks with 4-bit coverage.
Its flash asset is 3,680 bytes, excluding code, constants and the cached
font object. The first call to `TIconsFontAwesome6.Font()` creates the
shared font. Ordinary UI imports include no icon asset. Graphics2D can
also use the font via `SetFont()` and `DrawText()`.

## Building a subset

Choose a matching font file and a BlitzMax header from
[IconFontCppHeaders](https://github.com/woollybah/IconFontCppHeaders/tree/6691a4f).
The generator reads `TIcons...` and `Const ICON_...:String = Chr($...)`
declarations. It emits the same type with just the selected names and a
`Font()` function. Import only one generated module for a given type and
omit the original header. The names are compile-time constants, so there
is no runtime name lookup. Aliases share a bitmap. Missing names or code
points fail generation. Verify that the font family, style and version
agree with the header, especially for private-use code points.

From the embedded.mod directory, with Python, Pillow and fonttools installed
on the development machine, build a separate project module like this.

```sh
python3 tools/iconfont.py fa-solid-900.ttf IconsFontAwesome6.bmx gear ICON_WIFI \
    --size 24 --bits 1 --root .. --module MyApp.Icons
```

Import `MyApp.Icons` instead of `Embedded.UI.Icons` in the
[usage example](../README.md#named-icon-glyphs). The two-icon asset uses
208 bytes. Select 1, 2 or 4 bits per pixel. Each glyph fits inside a square
cell with its aspect ratio preserved. Storage is 32 bytes plus 16 bytes
and `size * ceil(size * bits / 8)` bitmap bytes per distinct glyph.
Regenerate when changing the selection. Keep the generated module and EBF
file together, and include the source font's required notices and licence.

## Rebuilding the bundled font

The input files are [Font Awesome Free Solid 6.7.2](https://github.com/FortAwesome/Font-Awesome/blob/6.7.2/webfonts/fa-solid-900.ttf)
and [IconsFontAwesome6.bmx](https://github.com/woollybah/IconFontCppHeaders/blob/6691a4f/IconsFontAwesome6.bmx).
The font is distributed under the [SIL Open Font License 1.1](FONT-LICENSE.txt).
The original build used Pillow 13.0.0 and fonttools 4.69.1.

```sh
python3 tools/iconfont.py fa-solid-900.ttf IconsFontAwesome6.bmx \
    arrow-left battery-full bell check circle-info clock gear house \
    temperature-half volume-high wifi xmark --root .. --module Embedded.UI.Icons
```

The [home dashboard](../../examples/home_korvo.bmx) uses a separate 2,464-byte
subset under the same [font licence](FONT-LICENSE.txt). Import
`Embedded.UI.Icons.Home` on its own. To regenerate it with the same input files,
run the following command from embedded.mod.

```sh
python3 tools/iconfont.py fa-solid-900.ttf IconsFontAwesome6.bmx \
    house lightbulb temperature-half volume-high sun moon power-off wifi \
    --root .. --module Embedded.UI.Icons.Home
```
