' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import BRL.System
Import BRL.SystemDefault
Import Embedded.UI.Interactive
Import Embedded.UI.Rotation
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import ESP32.Drivers.Displays.RGB
Import ESP32.Drivers.Touch.GT1151

Global ui:TUIContext
Global group:TUIRotatedGroup
Global first:TUIButton, second:TUIButton
Global status:TUILabel
Global touch:TGT1151Touch
Global input:TUITouchInput
Global clicksA:Int, clicksB:Int, live:Int

Function Clicked(button:TUIButton)
	If ui.FocusedWidget() <> button Or Not button.Focused() Then RuntimeError "Incorrect child focus"
	If button = first Then
		clicksA :+ 1
	Else If button = second Then
		clicksB :+ 1
	Else
		RuntimeError "Unknown callback"
	End If
	Print "BUTTON,live=" + live + ",label=" + button.Text() + ",A=" + clicksA + ",B=" + clicksB
	If live Then status.SetText("Last tap: " + button.Text() + "    A: " + clicksA + "    B: " + clicksB)
End Function

Function EventAt(id:Int, x:Int, y:Int)
	input.HandleEvent(CreateEvent(id, touch, 0, 0, (x*10000+399)/799, (y*10000+239)/479))
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Then RuntimeError "Panel initialization"
Local config:TGT1151Config = ESP32S31Korvo1GT1151Config()
config.orientation = panel.Orientation()
touch = TGT1151Touch.Create(config, False)
If Not touch Then RuntimeError "Touch initialization " + GT1151LastError()
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
theme.SetFont(Spleen5x8Font(), 4)
ui = TUIContext.Create(panel, theme)
input = TUITouchInput.Attach(ui, touch)
If Not input Then RuntimeError "Touch binding"
status = ui.Root().Label("Rotated buttons")
group = TUIRotatedGroup.Create(260, 80, theme)
group.SetSize(360, 360)
ui.Root().Add(group)
Local row:TUIRow = group.Root().Row()
row.SetHeight(80)
row.SetGap(20)
first = row.Button("A")
second = row.Button("B")
first.SetWidth(120)
second.SetWidth(120)
first.OnClick(Clicked)
second.OnClick(Clicked)
group.SetRotation(370)
ui.Present()
If Not ui.FocusNext() Or ui.FocusedWidget() <> first Then RuntimeError "Focus A"
If Not ui.FocusNext() Or ui.FocusedWidget() <> second Then RuntimeError "Focus B"
If Not ui.FocusPrevious() Or ui.FocusedWidget() <> first Or Not ui.ActivateFocused() Then RuntimeError "Focus back"
Local cx:Int = group.X() + (group.Width()-260)/2 + 130
Local cy:Int = group.Y() + (group.Height()-80)/2 + 40
' The source centres are +/-70px horizontally; rotating 37 degrees gives +/-56,+/-42.
Local ax:Int = cx-56, ay:Int = cy-42, bx:Int = cx+56, by:Int = cy+42
EventAt(EVENT_TOUCHDOWN, ax, ay)
EventAt(EVENT_TOUCHUP, ax, ay)
EventAt(EVENT_TOUCHDOWN, bx, by)
EventAt(EVENT_TOUCHUP, bx, by)
If clicksA <> 2 Or clicksB <> 1 Then RuntimeError "Tap dispatch"
EventAt(EVENT_TOUCHDOWN, ax, ay)
EventAt(EVENT_TOUCHMOVE, bx, by)
EventAt(EVENT_TOUCHUP, bx, by)
EventAt(EVENT_TOUCHDOWN, cx, cy)
EventAt(EVENT_TOUCHUP, cx, cy)
EventAt(EVENT_TOUCHDOWN, cx-160, cy-150)
EventAt(EVENT_TOUCHUP, cx-160, cy-150)
If clicksA <> 2 Or clicksB <> 1 Then RuntimeError "False activation"
ui.ClearFocus()
clicksA = 0
clicksB = 0
live = True
status.SetText("Tap A, then B")
ui.Present()
If Not touch.StartEvents() Then RuntimeError "Touch polling"
Print "BUTTON,ready"
While True
	PollSystem()
	ui.Present()
	Delay(5)
Wend
