# Embedded.UI.Cache

Import this optional module for full-buffer applications. Both features
are off until requested and work independently. The module depends on
Embedded.UI and a small native RGB565 codec. It needs no interactive
adapter, hardware-specific import, worker thread or per-frame allocation.

## Cache a rectangle

```blitzmax
Import Embedded.UI.Cache

Global revision:Long
Function PageRevision:Long()
    Return revision
End Function

' During setup, with the application display and theme
Local ui:TUICachedContext = TUICachedContext.CreateCached(display,theme)
Local page:TUIColumn = ui.Root().Column()
page.SetGrow()
Local message:TUILabel = page.Label("Ready")
Local snapshot:TUIRegionCache = ui.CacheRegion(page,24*1024,PageRevision)
ui.Present()

' On a model change
revision :+ 1
message.SetText("Connected")
ui.Present()
```

Register each region once, after attaching the widget. Registration returns
Null for an unsupported raster, missing callback, detached widget or budget
below four bytes. Each registration reserves the requested managed byte array
and a small fixed entry. Total payload capacity is the sum of the budgets.
No automatic growth or eviction occurs. `ReleaseCaches()` drops all entries.
`Close()` also releases them.

The cache holds the **final pixels** inside the widget bounds, including
backgrounds, children and intersecting siblings. Use a pure, fast callback
that returns the same nonnegative Long only when those pixels are identical.
Increment a revision for any relevant change or derive it from the model.
Return a negative value to bypass transient states such as pressed child
controls or animations. The callback can run more than once per frame.
Keep using ordinary widget setters or `Invalidate()` to schedule updates.
Changing a key by itself does not schedule a render.

A larger paint (including the first frame) can populate the cache. A hit
requires an exact dirty rectangle, the same position, size and key, a visible
widget and ancestors, and no overlapping focus, pressed widget or pressed
ancestor. Overlays and toasts bypass caching. Smaller dirty clips draw
normally. `Clear()` forgets the pixels, `SetEnabled(False)` clears and
disables the entry. `ui.InvalidateAll()` clears every entry and forces a
fresh draw, useful for changes to layout, theme or artwork. If run-length
encoding exceeds the budget the freshly drawn image remains intact.
Inspect `BytesUsed()`, `HitCount()`, `MissCount()` and `OverflowCount()`.
Miss counts are eligible exact-rectangle lookups that could not replay.

Both optimizations require an addressable full RGB565 or RGB565BE buffer,
an opaque root and an unrotated, untranslated root view. Unsupported paths
keep ordinary rendering. Use the existing partial context for strip or tile
rendering. The [Korvo example](../../examples/home_korvo.bmx) shows how to
cache one retained tab while leaving the other pages and tab bar uncached.

## Defer back-buffer copying

```blitzmax
Local enabled:Int = ui.SetDeferredPreservation(True,100000)
```

The second argument is a minimum area in pixels (default 1). The method
returns False and keeps standard presentation when the driver cannot
guarantee a safe two-buffer swap. The ESP32 RGB driver opts in only for its
own double-buffered raster. Other drivers inherit a conservative default.

The UI must own all drawing and swaps until deferred preservation is
disabled. Each successful discard swap copies all submitted rectangles
except the largest qualifying one. If the next render fully repaints that
rectangle, it skips the old copy. Otherwise the UI first restores it from
the still-readable scanout. This can shift work to the next small update.
`CopiedPixels()` counts copies made by this context, excluding driver-internal
copies. `AvoidedPixels()` counts deferred pixels replaced by a later draw.

`Frame()` and `Graphics()` complete outstanding preservation before returning.
Call `SynchronizeFrame()` before reading a previously retained buffer reference.
Do not independently swap, retarget or close the display. Disable with
`SetDeferredPreservation(False)` or call `ui.Close()` before closing the display.
A failed presentation schedules a full redraw for the next attempt.
