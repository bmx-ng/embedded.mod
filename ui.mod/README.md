# Embedded.UI

`Embedded.UI` is a small retained user-interface layer for embedded displays.
It provides rows, columns and stacks, styled controls, focus navigation,
semantic events, scrolling, selectable lists, tabs and popup overlays, dialogs
and queued notifications. Optional control construction lives in
`Embedded.UI.Controls`, while touch handling lives in
`Embedded.UI.Interactive`. Rendering uses
`Embedded.Graphics2D`, so the same widget code can sit over mono or colour
display drivers.

## Basic structure

Create a context from a display, then add widgets to its root column:

```blitzmax
SuperStrict

Import BRL.Event
Import Embedded.UI
Import Embedded.UI.Interactive

Local ui:TUIContext = TUITouchInput.CreateContext(display, touch)
Local page:TUIColumn = ui.Root()

page.SetPadding(12)
page.SetGap(8)
page.Label("Settings")

Local enabled:TUICheckBox = page.CheckBox("Enabled")
Local save:TUIButton = page.Button("Save")

While True
    PollSystem()
    ui.Present()
Wend
```

The application retains its widget references and updates them directly.
`Present()` lays out invalid widgets, draws their dirty regions, advances any
active touch-scroll momentum when touch is configured, and presents the changed
display area.

### Display-only dashboards

A touch screen is optional. Sensor panels and other read-only dashboards can
use the same cards, labels, images, gauges, progress bars, status indicators
and sparklines without installing a touch device:

```blitzmax
Local ui:TUIContext = TUIContext.CreateDisplayOnly(display, theme)
Local page:TUIColumn = ui.Root()

Local temperature:TUIArcGauge = page.ArcGauge(-20, 60, 21)
Local history:TUISparkline = page.Sparkline(60)

While True
    temperature.SetValue(ReadTemperature())
    history.AddValue(temperature.Value())
    ui.Present()
Wend
```

A display-only context does not register for touch events, perform hit-testing,
or traverse the widget tree for touch-scroll momentum. Programmatic updates and
page changes still work, as do explicit focus operations if physical buttons,
an encoder or another application input source needs them.

Only import `Embedded.UI.Interactive` when touch is required. It owns the touch
driver dependency, global event hook, contact adapter and pointer/drag state
machine, and automatically imports `Embedded.UI.Controls`; these are absent
from a firmware image which imports only `Embedded.UI`.
`TUITouchInput.Attach()` can also add touch to an existing
context, while `CreateContext()` and `CreateContextWithBuffer()` provide
one-step construction.

## Layout and controls

Containers create their children with `Row()`, `Column()`, `Stack()`,
`ScrollView()` and `List()`. Common controls include labels, buttons,
checkboxes, switches, sliders and progress bars. Requested sizes, grow factors,
alignment, margins, padding and gaps determine layout without allocating a new
tree for every frame.

Passive presentation widgets such as labels, cards, images, gauges, progress
bars, indicators and sparklines need only `Embedded.UI`. Import
`Embedded.UI.Controls` for buttons, lists, tabs, selection/value controls,
popup menus and dialogs. This is useful for a non-touch device driven by GPIO
buttons or an encoder: it includes the controls without including a touch
driver or pointer state. Importing `Embedded.UI.Interactive` installs both the
standard controls and touch support automatically.

Controls support touch and explicit focus navigation. A non-touch input adapter
can use `FocusNext()`, `FocusPrevious()`, `ActivateFocused()` and
`AdjustFocused()` on the context. An application can map those operations to
GPIO buttons, an encoder, keypad or keyboard events. Focus changes emit
`EVENT_UIFOCUSCHANGED`; disabling or hiding a focused control safely releases
focus.

The theme controls the focus outline colour, width and inset. Set
`theme.focusWidth = 0` to hide every outline while preserving focus semantics,
or call `widget.SetFocusIndicatorVisible(False)` to hide it for one widget
without removing that widget from focus traversal.

Raw touch events are consumed only to update widget interaction state. Buttons
emit `EVENT_UIACTION`; checkboxes, switches and sliders emit
`EVENT_UIVALUECHANGED`. The event source identifies the widget and `event.data`
contains the new integer value where applicable. Controls also offer typed
callbacks. Programmatic value changes update the display without pretending
that the user performed the change.

## Scrolling and selection

`TUIScrollView` clips a natural-height vertical child layout into its assigned
viewport. It supports touch dragging, an optional position indicator,
programmatic scrolling and automatic visibility of focused descendants:

```blitzmax
Local scroll:TUIScrollView = page.ScrollView()
scroll.SetGrow(1)
scroll.SetScrollIndicatorVisible(True)

scroll.Label("First row")
scroll.Label("Second row")
```

Touch scrolling uses direct finger tracking by default. Applications running on
a display with sufficient presentation throughput can opt into integer,
time-based momentum with `SetMomentumEnabled(True)`. A released flick then
continues moving and decelerates predictably, stopping at either boundary. Use
`StopMomentum()` to stop a movement already in progress.

`TUIList` adds selectable `TUIListItem` children:

```blitzmax
Local list:TUIList = page.List()
list.SetGrow(1)
list.Item("Wi-Fi")
list.Item("Bluetooth")
list.Item("Display")
list.SetSelectedIndex(0)
```

User selection emits `EVENT_UISELECTIONCHANGED` with the list as its source and
the selected index in `event.data`. `OnSelectionChanged()` installs a direct
callback. Programmatic `SetSelectedIndex()` changes selection without pretending
that the user activated it. `MoveSelection()` clamps at the first and last item,
keeps the selected item focused, and scrolls it into view.

## Tabs, menus and combo boxes

`TUITabView` retains each page and only lays out and draws the selected one:

```blitzmax
Local tabs:TUITabView = page.TabView()
tabs.SetGrow(1)

Local general:TUITabPage = tabs.Page("General")
general.Label("General settings")

Local network:TUITabPage = tabs.Page("Network")
network.Label("Network settings")
```

Touching or explicitly activating a tab emits `EVENT_UISELECTIONCHANGED` with
the tab view as its source. `SetSelectedIndex()` switches pages
programmatically without emitting a user action.

## Page navigation

`TUIPageStack` provides application-style navigation while retaining every
page and its widget state:

```blitzmax
Local navigation:TUIPageStack = page.PageStack()
navigation.SetGrow(1)

Local home:TUIPage = navigation.Page("Home")
Local open:TUIButton = home.Button("Open settings")

Local settings:TUIPage = navigation.Page("Settings")
Local back:TUIButton = settings.Button("Back")

navigation.Push(settings)
```

The first page becomes the root automatically. `Push()` adds another page,
`Pop()` returns to its predecessor, and `Replace()` changes the current page
without changing the stack depth. Pages are hidden rather than destroyed, so
values, scroll positions and other retained state survive navigation. Popping
also restores the widget that was focused on the previous page. History has a
fixed `UIPageStackMaximum` capacity and Push/Pop do not allocate.

`TUIContext.Back()` first dismisses an open menu or dialog, then pops the
deepest visible page stack. It returns false at the root so an application can
handle an otherwise unconsumed system Back action. Navigation invokes the
optional `OnPageChanged()` callback and emits `EVENT_UIPAGECHANGED`; the event
data contains the new stack depth.

## Cards, grids and optional page chrome

Dashboard structure is composable rather than mandatory. `TUICard` is a
styled vertical container, while `TUIGrid` places ordinary widgets into equal
cells. A grid can use a fixed number of columns or derive a responsive count
from `SetMinimumColumnWidth()`. A child may occupy more than one column with
`SetGridSpan()`:

```blitzmax
Local header:TUIHeader = page.Header("Device dashboard")
header.Action("Settings", OpenSettings)

Local grid:TUIGrid = page.Grid(3)
grid.SetGap(10)
grid.SetRowHeight(96)

Local status:TUICard = grid.Card("System")
status.StatusIndicator("Online", True)

Local activity:TUICard = grid.Card("Activity")
activity.SetGridSpan(2)
activity.ProgressBar(0, 100, 68)

Local navigation:TUINavigationBar = page.NavigationBar()
navigation.Action("Home")
navigation.Action("Settings", OpenSettings)
```

`TUIHeader` provides an optional Back button, a growing title and trailing
action buttons. Its built-in Back action calls `TUIContext.Back()`. A
`TUINavigationBar` gives each action equal width. Headers, navigation bars,
cards and grids are independent widgets: applications may use any combination,
style them through the theme or omit them entirely. They do not require a page
stack and remain usable in tabs, dialogs and ordinary container trees.

A combo box owns a persistent popup and reports user selections through the
same selection event:

```blitzmax
Local mode:TUIComboBox = page.ComboBox()
mode.AddItem("Automatic")
mode.AddItem("Station")
mode.AddItem("Access point")
mode.SetSelectedIndex(0)
```

Applications can also construct a reusable popup menu. It is attached to the
context rather than the page layout:

```blitzmax
Local menu:TUIPopupMenu = ui.PopupMenu()
menu.Item("Rename")
menu.Item("Delete")
ui.ShowOverlay(menu, x, y, width)
```

Only one overlay is active in a context. Focus traversal remains inside it;
selection or `DismissOverlay()` restores the previous focus. A touch outside
the overlay dismisses it by default and is consumed, so it cannot accidentally
activate the control underneath. Use
`ShowOverlay(menu, x, y, width, UILayoutAuto, False)` for a modal overlay which
ignores outside touches.

An active row, column, stack, grid, card or dialog with a visible rectangular
background can hide the paint work beneath it. For each dirty rectangle or
strip, the renderer checks the current style. It skips covered widget content
and keeps visiting descendants that can extend outside their parent. Toasts
still paint last. Layout and model updates continue behind the overlay, so
dismissing it reveals the latest values. By default, a widget in the root tree
also skips scheduling a redraw when its entire ancestor-clipped damage rectangle
is behind that opaque overlay. An update confined to hidden content can therefore
avoid a display submission altogether. A partially covered rectangle is shortened when the overlay
covers one edge, or split in two when the overlay spans its width or height.
For corner and interior overlaps, a nonnegative region setup cost allows up to
four exposed rectangles. The default adjacency merge would join those rectangles
again, so it keeps the original damage in those cases. Splits also fall back
to the original rectangle when the bounded list lacks spare slots. Other
pending damage and display presentation may still merge the exposed rectangles. Overlay and toast changes, explicit context invalidations and layout
requests still take effect. Use `ui.SetOverlayDamageSuppression(False)` to
measure the effect independently of paint culling.

Custom containers can override `HasOpaqueBackground()` when their drawing
replaces every pixel in their bounds independently of the pixels underneath.
A subclass that uses the standard container fill can return
`_HasSolidContainerFill()`. Rounded corners and transparent backgrounds use
the ordinary paint traversal. Use `ui.SetOverlayCulling(False)` to compare
against that traversal. Keep widget drawing within its bounds and update
application state outside paint callbacks, which may be skipped or replayed.

## Choice, value and dialog widgets

Radio groups make the entire option label touchable and report the selected
index through `EVENT_UISELECTIONCHANGED`:

```blitzmax
Local quality:TUIRadioGroup = page.RadioGroup()
quality.Option("Economy")
quality.Option("Balanced")
quality.Option("Best")
quality.SetSelectedIndex(1)
```

A segmented control presents a small set of peer choices in one compact row.
Use it for modes or views rather than a large or changing collection:

```blitzmax
Local view:TUISegmentedControl = page.SegmentedControl()
view.AddItem("List")
view.AddItem("Grid")
view.AddItem("Chart")
```

`TUIStepper` provides precise bounded adjustment where a slider would be
ambiguous. Its fourth factory argument is the increment:

```blitzmax
Local copies:TUIStepper = page.Stepper(1, 9, 3, 1)
```

Decimal steppers use fixed-point units internally, keeping interaction
predictable while exposing `DecimalValue()` to application code:

```blitzmax
Local gain:TUIStepper = page.DecimalStepper(0.5, 5.0, 2.5, 0.5, 1)
```

The final argument selects the displayed decimal places. `ValueText()` returns
the same fixed-width representation shown by the control.

User changes emit `EVENT_UIVALUECHANGED` for a stepper and
`EVENT_UISELECTIONCHANGED` for radio groups and segmented controls. Their
`OnChange()` or `OnSelectionChanged()` callbacks offer the equivalent direct
notification. Programmatic setters do not emit user events.

Dialogs use the overlay layer and remain modal until an action is selected:

```blitzmax
Local dialog:TUIDialog = ui.Dialog("Apply settings?", "Changes take effect immediately.")
dialog.Action("Cancel", 0)
dialog.Action("Apply", 1)
dialog.OnResult(DialogClosed)
dialog.Show(320)
```

The chosen result is available through `Result()`, is passed to `OnResult()`,
and is emitted as `EVENT_UIACTION` with the dialog as the event source. Dialog
focus remains trapped inside the overlay and returns to the previous widget on
close.

Labels can opt into width-aware word wrapping with `SetWordWrap(True)`.
Dialog messages enable this automatically and their height is calculated from
the width passed to `Show()`.

## Toast notifications

Toasts are non-modal messages drawn above both normal content and overlays.
They never take focus and do not intercept touch input:

```blitzmax
ui.Toast("Settings saved", 2500, UIToastSuccess)
ui.Toast("Signal is weak", 3500, UIToastWarning)
```

Kinds are `UIToastInfo`, `UIToastSuccess`, `UIToastWarning` and
`UIToastError`. The duration is in milliseconds; use zero for a persistent
notification which must be closed explicitly:

```blitzmax
Local offline:TUIToast = ui.Toast("Offline mode is active", 0, UIToastWarning)
' Later:
offline.Close()
```

Up to three toasts are visible by default. New bottom-anchored messages push
older messages upward; top-anchored messages push them downward. The stack
closes its gaps whenever a notification expires or is dismissed. Configure it
with `SetToastVisibleLimit()`, `SetToastGap()` and `SetToastMargin()`. A visible
limit of one provides strictly sequential FIFO presentation.

`SetToastPlacement()` selects the context default from nine anchors ranging
from `UIToastTopLeft` to `UIToastBottomRight`. The optional fourth `Toast()`
argument or `TUIToast.SetPlacement()` can override it for one message.

Messages beyond the visible limit are retained in FIFO order, up to
`UIToastQueueMaximum` pending messages. `Toast()` returns `Null` when that
bound is reached. `DismissToast()` closes the newest visible toast and advances
the queue, while `DismissToast(toast)` can dismiss a specific visible toast or
cancel a queued message. `ClearToasts()` removes every visible and pending
notification. Messages wrap automatically to the available display width.

## Dashboards and widget images

Dashboard widgets share the existing retained layout and dirty-region model:

```blitzmax
Local link:TUIStatusIndicator = page.StatusIndicator("Network", True)

Local temperature:TUIArcGauge = page.ArcGauge(-20, 80, 23)
temperature.SetLabel("Temperature")
temperature.SetUnit(" C")

Local history:TUISparkline = page.Sparkline(60)
history.SetRange(0, 100)
history.AddValue(42)

Local setPoint:TUIRotaryDial = page.RotaryDial(0, 100, 50)
setPoint.SetStep(5)
```

`TUIStatusIndicator` is a compact labelled state lamp. `TUIArcGauge` draws a
read-only 270-degree meter with optional ticks, units and value text.
`TUISparkline` owns a fixed-capacity rolling sample buffer: once full, adding a
sample replaces the oldest one without allocating. It can use an explicit
range or calculate one from the retained samples.

`TUIRotaryDial` is interactive. Horizontal dragging is the default: drag right
to increase and left to decrease. Use
`SetDragDirection(UIDialDragVertical)` to instead drag upward to increase and
downward to decrease. Both modes avoid the discontinuity that angle-following
knobs have near their end stops. User changes use `EVENT_UIVALUECHANGED` and
`OnChange()`. Focused dials also respond to `AdjustFocused()`.

Images are optional presentation rather than part of widget behaviour.
`TUIButton.SetStateImages()` accepts normal, pressed and disabled artwork, so
an image-backed button retains the same touch, focus and action semantics as a
themed button. Status indicators accept inactive and active images. Arc gauges
and rotary dials accept an optional face image, then draw their live value over
it. Without images all four controls render from primitives and remain suitable
for monochrome displays.

## Rotating a widget group

Import `Embedded.UI.Rotation` to composite a widget and its descendants at
an arbitrary clockwise angle. Build the subtree once and keep references to
its normal widgets. Changes to a child invalidate the group automatically.

```blitzmax
Local group:TUIRotatedGroup = TUIRotatedGroup.Create(128, 96, ui.Theme())
If Not group Then RuntimeError "Cannot create rotated group"
group.SetSize(180, 180)
ui.Root().Add(group)
Local column:TUIColumn = group.Root().Column()
column.Label("LOAD")
Local gauge:TUIArcGauge = column.ArcGauge(0, 100, 30)
gauge.SetHeight(65)
group.SetPivot(64, 48)
group.SetRotation(375)  ' 37.5 degrees clockwise
ui.Present()

gauge.SetValue(78)
ui.Present()
```

The group uses a fixed RGB565 source raster with an opaque background. The
128×96 example uses 24,576 bytes for pixels plus the inner UI and graphics
contexts. The source is centered in the assigned layout slot and clipped at
its edges. Pixels outside the rotated rectangle show the underlying scene.
Rotation uses the Graphics2D nearest-neighbour sampler. The pivot is a source
pixel, initially at the center. Changing the pivot or angle invalidates the
slot and reuses the source. Ordinary child updates map their source damage
through the pivot and rotation into the host slot. A slider value change covers
the old and new thumb positions and the intervening track. Layout and full
source invalidations can still redraw the whole slot. The cached raster is
refreshed on the next visible draw, once across all strips. Parent layout reserves one slot for the group.

For buttons, import `Embedded.UI.Interactive` and attach the touch device to
the outer UI as usual. Put buttons under `group.Root()` and set their normal
`OnClick()` handlers. The touch adapter maps screen coordinates back into
the source tree using the same pivot, angle and rounding as image sampling.
A down on one button and a release over its neighbour cancels the click.
Clicks in the empty corners of the slot pass through to the surrounding UI.

`ui.FocusNext()` and `ui.FocusPrevious()` traverse the children in layout
order, continuing to siblings outside the group. `button.RequestFocus()`,
`ui.FocusedWidget()` and `ui.ActivateFocused()` use the actual child. Its
focus outline and pressed state rotate with it. See the
[two-button Korvo example](../benchmarks/graphics2d/ui_rotated_touch_korvo.bmx).

The [rotated slider example](../benchmarks/graphics2d/ui_rotated_slider_korvo.bmx)
checks every integer value on a 37° track in both directions through the touch
adapter, then enables live GT1151 input. Drag from the upper-left end toward
the lower-right to increase the value. The status label shows the current
value, and serial output records changes and press/release transitions with
millisecond timestamps.

## Themes and rendering cost

`TUITheme.Dark()` supplies a complete default theme and can use any imported
bitmap font. Individual widget styles may override font scale, colours, border,
corner radius and padding. `SetButtonMinimumHeight()` keeps button touch targets
independent of bitmap-font dimensions. `SetSelectionMinimumHeight()` does the
same for combo boxes and their selectable dropdown rows. An explicit widget
height still wins.

The implementation's scope, bounded-runtime rules and acceptance criteria are
recorded in [DESIGN.md](DESIGN.md).

Scrolling invalidates the scroll viewport because its children move. Keep list
viewports and item decoration proportionate to the display and update rate.
Momentum itself uses only integer arithmetic and does not allocate per frame.

### Group opacity

A cached group from `Embedded.UI.Rotation` can composite a dialog or another
subtree at opacity 0–255, with or without rotation. Construct it with a pixel
storage budget when memory is constrained.

```blitzmax
Local group:TUIRotatedGroup = TUIRotatedGroup.CreateBounded(176, 96, 33792, ui.Theme())
If group Then
    group.Root().Label("Load limit")
    group.SetOpacity(128)
    ui.Root().Add(group)
End If
```

The descendants paint into one fixed, opaque RGB565 source. Each intersecting
destination clip blends the finished source once against the current backdrop.
Overlapping text and controls therefore fade together. The group's rectangular
background participates in the blend. A transparent overlay host must allow
the widgets underneath to invalidate and repaint. SetOpacity affects painting;
use SetVisible or dismiss the overlay to change input routing.

CreateBounded returns Null before allocating pixels when the budget is too
small. RasterBytes reports the pixel payload (two bytes per source pixel).
This cache is reused for every update and strip. Budget separately for UI
objects, destination strips and scanout buffers.

For a timed linear fade, supply the same monotonic millisecond clock to the
group when starting the transition and when sampling it before an update.

```blitzmax
group.SetOpacity(0)
group.FadeTo(255, 1000, UInt(MilliSecs()))
' In the update loop, before presenting:
group.AdvanceFade(UInt(MilliSecs()))
ui.Present()
```

To reverse, call `group.FadeTo(0, 1000, UInt(MilliSecs()))`. The group samples
the old fade at that timestamp, then travels from that opacity toward zero.
The duration parameter is the time for a full 255-step change, so reversing
at half opacity takes about half that time. A late update samples the current
position directly. AdvanceFade returns False at the endpoint. The application
can dismiss the dialog after it reaches zero. SetOpacity cancels an active
fade, and the animation uses the group's existing raster.

For repeated gauge drawing across strips, configure the backing raster's
`SetArcCacheBudget(4096)` to reuse track and value arc geometry, and optionally
call `gauge.SetTickCacheBudget(176)` for a ten-division gauge. The eleven tick
marks use four center-relative integer offsets each. Moving the gauge or
changing its value reuses these offsets. A change in tick count or inner radius
recomputes them. A budget too small for the current tick count leaves direct
tick drawing available.

### Adaptive partial rendering

Import `Embedded.UI.Partial` and opt in when creating the UI. The row count
specifies the allocation in full-width rows.

```blitzmax
Local ui:TUIContext = TPartialUIContext.CreatePartial(display, 24, theme, 1, True)
If ui Then
    ui.Root().Label("Ready")
    ui.Present()
End If
```

With RGB565 at 800 pixels wide, 24 rows reserve 38,400 bytes. A narrow dirty
rectangle fits more rows into that same allocation, so its widgets are drawn
fewer times. A full-width redraw still uses 24 rows per tile. The renderer
honors the display's row-alignment and full-row requirements.

For memory with a particular placement, use
`TPartialUIContext.CreateWithWorkspace(display, pixels, bytes, theme)` and
keep the memory alive while the UI uses it. Both adaptive constructors submit
one tile synchronously at a time. The default CreatePartial path continues to
use fixed strips and supports two buffers on queued displays.

### Gradient backgrounds

Set the two endpoints on a rectangular background style. The same properties
work for rounded backgrounds. Zero is the default gradient axis and selects
the solid background path.

```blitzmax
theme.progress.cornerRadius = 12
theme.progressFill.background = $188cbe
theme.progressFill.gradientEnd = $80e8af
theme.progressFill.gradientAxis = GraphicsGradientHorizontal
```

The progress indicator uses the current filled width as its gradient width.
A horizontal gradient therefore repaints the previously filled area when
the value changes. A vertical gradient retains the narrower edge damage.
Style copies preserve both gradient properties. As with other direct style
edits, invalidate the affected widget after changing a style on screen.

## Coordinated surface colours and scales

Cards and buttons can share a palette. Create it once and attach it to each
widget that should use the same surface colours. The palette derives pressed
and disabled colours and a border from the base. An optional second colour
and axis give the surface a gradient. Text, artwork, corner radius and border
width still follow the widget style. Call `SetSurfacePalette(Null)` to restore
the style colours.

```blitzmax
Local card:TUICard = ui.Root().Card("Temperature")
Local palette:TUISurfacePalette = TUISurfacePalette.Create($254e74, $19314d, GraphicsGradientVertical)
card.SetSurfacePalette(palette)
card.ProgressBar(-20, 40, 19).SetSize(240, 18)
card.Scale(-20, 40, 6, 2).SetSize(240, 26)
Local apply:TUIButton = card.Button("Apply")
apply.SetSurfacePalette(palette)
```

The scale uses the label style's font, size and foreground. The example draws
six major intervals with a minor tick halfway through each one. Pass `True`
as the fifth argument for a vertical scale, with the first value at the
bottom. Endpoints may descend. `Configure()` changes the scale and caches its
integer labels. Each scale supports up to 16 major intervals and eight
subdivisions per interval. When space is tight, colliding labels are skipped
while their ticks remain visible. Scales work in display-only contexts. The
example's button factory requires `Embedded.UI.Controls` or
`Embedded.UI.Interactive`.

## Dashboard widgets and text entry

`Embedded.UI.Dashboard` adds display-only widgets. Create a widget, then pass
it to the parent container's `Add()` method. Sizes and capacities are chosen
at setup. A factory returns Null for unsupported dimensions.

```blitzmax
Local table:TUITable = TUITable.Create(3, [140,120,140], 42)
table.SetAlignment(1, TextAlignRight)
table.SetCell(0, 0, "Outdoor")
table.SetCell(0, 1, "19.8")
table.SetCell(0, 2, "Online")
ui.Root().Add(table)
table.SetAlarm(0, True)
```

* **Table.** Column widths and row height are fixed in pixels. A changed cell
  invalidates its own rectangle. A row alarm invalidates a three-pixel leading
  strip. Text is clipped inside each cell. The table supports up to 65,536 cells.
* **Styled text.** `TUISpanLabel.Create(4)` reserves four single-line spans.
  Use `SetSpan(index, text, font, colour, scale)` to set each one. The largest
  ascent determines the shared baseline. Explicit widget bounds clip long text.
* **Chart.** `TUISeriesChart.Create(2, 60, -20, 40)` gives two series sixty
  samples each and a common Y range. `Append(series, value)` clamps the value
  to that range and overwrites the oldest sample when the ring fills. The
  newest sample is at the right edge. Append one sample per series per tick
  for time-aligned traces. Configure colours with `SetSeriesColor()` and
  place a vertical `TUILinearScale` beside the plot for labelled ticks.
* **Shadow and outline.** Add an automatically sized opaque card or panel
  inside a `TUIDecoratedFrame`. Call
  `SetDecoration(offsetX, offsetY, shadowColour, outlineWidth, outlineGap, outlineColour)`.
  The frame reserves room around the panel for the hard shadow and spaced outline.
  Moving, hiding or dismissing the frame includes those pixels in its damage.
  The theme's existing `focusInset`, `focusWidth` and `focusColor` style focus rings.

Two styling options are available in the base UI module. Apply straight edge
accents with `widget.SetBorderEdges(TUIBorderEdges.Create(left, top, right, bottom, colour))`.
The widths are independent and the edges draw inside the widget. Pass Null
to clear them. Use `SetIcon(image, trailing, gap, tint)` on a button, list
item or label, including `header.TitleLabel()`. The image keeps its intrinsic
size. The default placement is leading with a four-pixel gap and a white tint.

`Embedded.UI.Entry` adds two input widgets. Both use the existing focus and
pointer hooks. Touch applications also import their usual input adapter.

```blitzmax
Global nameField:TUITextField = TUITextField.Create(24, "Station")
Local pad:TUIButtonMatrix = TUIButtonMatrix.Create(["1","2","3","4","OK","Cancel"], 3)
ui.Root().Add(nameField)
ui.Root().Add(pad)
pad.OnKey(TypedKey)
nameField.BeginEdit()

Function TypedKey(pad:TUIButtonMatrix, index:Int)
    Select index
        Case 4
            nameField.Accept()
        Case 5
            nameField.Cancel()
        Default
            nameField.Insert(pad.KeyLabel(index))
    End Select
End Function
```

The keypad copies its labels at setup and supports up to 256 equal-sized keys,
including an incomplete last row. Focus adjustment steps through keys and
activation invokes the same callback as a pointer release. A text field's
capacity is measured in UTF-16 code units. It rejects line breaks, controls,
unpaired surrogates and edits exceeding that capacity. Cursor movement and
deletion preserve surrogate pairs. Edits can allocate strings, while paint
reuses the cached text and cursor prefix. Route physical key events to the
active editor's `HandleKeyEvent(event)`. Use `OnFinish()` to observe accept
or cancel. This keeps event routing under application control when a keypad
temporarily takes focus.

### Direct numeric entry for a stepper

Import `Embedded.UI.Entry` to attach one numeric keypad to several steppers.
For example, a temperature setpoint can use half-degree increments while a
counter on the same screen accepts whole numbers.

```blitzmax
Local editor:TUINumericKeypad = TUINumericKeypad.Create()
Local setpoint:TUIStepper = ui.Root().DecimalStepper(-20, 40, 21.5, 0.5, 1)
Local counter:TUIStepper = ui.Root().Stepper(0, 2000, 250, 1)
setpoint.SetEditor(editor)
counter.SetEditor(editor)
```

Tap either side to step, or tap the centre to enter an exact value. With focus
navigation, activate to open the keypad and use adjustment to step. The first
digit replaces the displayed value. Del edits the current draft, Clear empties
it, and the sign and decimal keys appear for signed ranges and decimal modes
respectively. OK checks precision and range, then sends the usual stepper
change notification once if the value changed. Direct entry accepts any value
representable in range at the configured precision. For example, 21.2 is valid
with one decimal place and a 0.5 increment. The next plus tap gives 21.7.

Cancel, Back and an outside tap discard the draft. The editor uses the
context's single overlay slot and opens when that slot is free. Pass Null to
`SetEditor()` to return to the ordinary stepper. Touch applications attach
their usual `TUITouchInput` adapter. The [Korvo fixture](../tests/stepper_entry.bmx)
runs scripted touch checks, then leaves both controls on screen for live input.

#### Sizing controls for fingers

Choose the size of each independently tappable region from the physical
panel density. A three-part stepper has three targets. A numeric keypad has
four rows and four columns. Android recommends a touch target of about 9 mm
in each direction. A small glyph can occupy the centre of a larger hit area.
[Android touch target guidance](https://support.google.com/accessibility/android/answer/7101858?hl=en).

For square pixels, multiply the desired millimetres by the panel's pixels
per inch and divide by 25.4, rounding up. The 4.3-inch 800×480 Korvo is about
217 pixels per inch, so the demo rounds a 9 mm target up to 80 pixels. It
centres the form and leaves space between the two steppers. Each stepper is
400×80 pixels. Use `editor.SetKeyTargetSize(80)` to request the same minimum
in both dimensions for each keypad key. The keypad also accommodates its
labels and fits within the available screen. Use the actual panel dimensions
when choosing this setting for another board.
[Korvo display specification](https://developer.espressif.com/workshops/introduction-to-esp32-with-vision/overview-devboard/).

### Touch rollers

Import `Embedded.UI.Entry` for a vertical picker with a fixed selection band.
For example, a timer can put an hours roller beside a wrapping minutes roller.
Choose the row height from the touch target size of the panel.

```blitzmax
Local speed:TUIRoller = TUIRoller.Create(["Low","Medium","High"], 80, 3)
ui.Root().Add(speed)
speed.SetSelectedIndex(1)
speed.OnChange(SpeedChanged)

Function SpeedChanged(roller:TUIRoller)
    Print roller.SelectedText()
End Function
```

The factory copies the options at setup. Supply a nonempty list, a positive
row height, and an odd visible row count from 1 through 31. Pass True as the
fourth argument to wrap at the ends. The preferred height is row height times
visible rows. The rows share the assigned height if layout changes it.

Drag to preview options. Lift slowly, pause before lifting, or release a drag
outside the roller to keep the row under the centre band. A quick flick
released inside coasts a few rows and decelerates into a centred selection.
Touch again to interrupt the glide. A tap selects a visible row directly.
Call `SetMomentumEnabled(False)` for immediate snapping on every release.
The touch context advances motion during `Present()`. The selection callback
fires once when the value settles. A roller inside a scroll view owns a drag
beginning on the roller. Focus adjustment moves by the
requested number of options. A changed user selection invokes `OnChange()`
and emits `EVENT_UISELECTIONCHANGED` with the zero-based index. Programmatic
`SetSelectedIndex()` is silent. Drawing visits only visible rows and their
clipped neighbours and reuses the stored labels during a drag.
[Runnable hours and minutes example](../tests/touch_roller.bmx).

### Digit-editing spinbox

Use a spinbox for a value whose individual decimal places matter. Tap a digit
to highlight it, then tap the left or right button to subtract or add one at
that place. With focus navigation, activation cycles from finer to coarser
digits and adjustment changes the value. Adjustments carry and borrow across
digits and stop at the inclusive range limits.

```blitzmax
Import Embedded.UI.Entry

' Stored in kHz, displayed in MHz with three decimal places.
Local frequency:TUISpinBox = TUISpinBox.Create(0, 999999, 145500, 3, 80)
ui.Root().Add(frequency)
frequency.SetSelectedDigit(2)  ' 0.100 MHz
frequency.OnChange(FrequencyChanged)

Function FrequencyChanged(box:TUISpinBox)
    Print box.Value() + " kHz"
End Function
```

The factory takes minimum, maximum, initial value, decimal places (0–9) and
preferred touch size in pixels. The smallest stored unit is always one.
The range determines the number of digit cells, including leading zeros.
Digit index zero is the rightmost digit. The preferred width accommodates
one touch target per digit plus the two adjustment buttons.
`SetValue()`, `SetRange()` and `SetSelectedDigit()` are silent. Each user
adjustment that changes the value calls `OnChange()` and emits
`EVENT_UIVALUECHANGED` with the new scaled integer.
[Runnable Korvo tuning control](../tests/touch_spinbox.bmx).

## Named icon glyphs

Buttons, tab selectors, list items and labels (including `header.TitleLabel()`) accept a
single glyph from a separate bitmap font. The optional
[Embedded.UI.Icons](icons.mod/README.md) module supplies 12 Font Awesome
Free Solid icons. Import it only where needed.

```blitzmax
Import Embedded.UI.Icons

' Inside the UI setup, after creating ui
Local icons:TBitmapFont = TIconsFontAwesome6.Font()
Local settings:TUIButton = ui.Root().Button("Settings")
settings.SetIconGlyph(icons, TIconsFontAwesome6.ICON_GEAR)
Local signal:TUILabel = ui.Root().Label("Connected")
signal.SetIconGlyph(icons, TIconsFontAwesome6.ICON_WIFI, True, 8, $40e090)
```

`SetIconGlyph(font, glyph, position, gap, tint, scale)` uses the current caption
foreground by default, including state changes. The default position is
leading with a four-pixel gap. An empty caption has no gap. The icon has its own integer scale, default 1. Pass `UIIconLeading`,
`UIIconTrailing`, `UIIconAbove` or `UIIconBelow` as the position. The original
False and True arguments still select leading and trailing placement.
`SetIcon()` accepts the same positions for intrinsic-size images. Above and
below centre the icon and text horizontally. A missing
glyph or more than one code point returns False and keeps the previous
icon. `GetIconGlyph()` returns the selected string. `SetIcon(image)`
replaces it and `SetIcon(Null)` clears either kind.

See [the Korvo touch demo](../tests/touch_icons.bmx) for an interactive grid.

## Bottom navigation and presets

A tab view can serve as a bottom bar. Each page retains its controls and
state. Touch and focus use the entire selector, including its caption.

```blitzmax
Import Embedded.UI.Icons.Home

Local icons:TBitmapFont = TIconsFontAwesome6.Font()
Local tabs:TUITabView = ui.Root().TabView()
tabs.SetGrow()
tabs.SetTabsAtBottom(True, 84)
Local home:TUITabPage = tabs.Page("Home", icons, TIconsFontAwesome6.ICON_HOUSE)
Local lights:TUITabPage = tabs.Page("Lights", icons, TIconsFontAwesome6.ICON_LIGHTBULB)
lights.Slider(0, 100, 80)

Local presets:TUISegmentedControl = home.SegmentedControl()
presets.SetHeight(80)
presets.AddItem("Day", icons, TIconsFontAwesome6.ICON_SUN)
presets.AddItem("Night", icons, TIconsFontAwesome6.ICON_MOON)
```

Tabs default to icons above text and segments to leading icons. Pass a
fourth position argument to change either. Use `tabs.TabButtonAt(index)`
to set an image, tint, gap or scale after page creation. The active selector
uses `theme.controlActive`. `SetTabsAtBottom(False)` restores top placement.
The height argument is a minimum in display pixels, limited by the available
space. When your layout has a known selector height, `tabs.SetTabHeight(84)`
overrides the minimum and skips measuring each selector during placement.
Choose a height that fits the icons and captions in every state.
`tabs.SetTabHeight(0)` restores automatic sizing.

Touching a segment applies `theme.controlPressed` to that segment alone.
The highlight follows your finger. A different selected segment keeps
`theme.controlActive` until release. Releasing outside cancels the tap.
The focus outline still surrounds the entire control.

`presets.ClearSelection()` silently removes the highlight after a
manual adjustment, allowing the same preset to be selected again.

The [Korvo home example](../examples/home_korvo.bmx) uses simulated values.
Tap a tile or a tab to open its controls. Day, Night and Away change all
three values and animate the brightness bar. The example selects a 90%
threshold for promoting dirty regions to a full-frame submission with
`ui.Graphics().SetDirtyFullThreshold(90)`. The default is 60%. This affects
presentation after UI rendering. The fixed region capacity still applies.

## Bounded rendering caches and deferred preservation

[Embedded.UI.Cache](cache.mod/README.md) is an optional full-buffer context.
Use `TUICachedContext.CreateCached(display,theme)` in place of
`TUIContext.Create(display,theme)` to access these independent options.

- `ui.CacheRegion(widget,bytes,revision)` stores a compressed RGB565 snapshot
  within an explicit byte budget. The revision callback identifies the final
  visual state. See [the Home demo](../examples/home_korvo.bmx) for a page key.
- `ui.SetDeferredPreservation(True,minimumPixels)` delays a large copy on
  compatible double-buffer displays. If the next draw replaces those pixels
  the copy is skipped. A False return leaves normal presentation enabled.

Existing UI imports and partial renderers do not include the cache module.
