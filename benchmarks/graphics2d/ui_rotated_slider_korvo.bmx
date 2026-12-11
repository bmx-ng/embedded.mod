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

Global ui:TUIContext, group:TUIRotatedGroup, slider:TUISlider, status:TUILabel
Global touch:TGT1151Touch, input:TUITouchInput
Global live:Int, changes:Int

Function Changed(widget:TUISlider)
	If ui.FocusedWidget() <> widget Then RuntimeError "Slider lost focus"
	changes :+ 1
	If live Then
		Print "SLIDER,value=" + widget.Value() + ",ms=" + MilliSecs()
		status.SetText("Value " + widget.Value() + " / 100")
	End If
End Function

' Forward project a source point on the track. The production input path uses
' the inverse sampler. The thumb centres are 272 source pixels apart.
Function Sample(id:Int, value:Int)
	Local offset:Double = (value - 50) * 2.72
	Local cx:Int = group.X() + (group.Width()-320)/2 + 160
	Local cy:Int = group.Y() + (group.Height()-48)/2 + 24
	Local x:Int = Int(cx + offset * 0.798635510 + 0.5)
	Local y:Int = Int(cy + offset * 0.601815023 + 0.5)
	input.HandleEvent(CreateEvent(id, touch, 0, 0, (x*10000+399)/799, (y*10000+239)/479))
End Function

Function Sweep(startValue:Int, stepValue:Int)
	Sample(EVENT_TOUCHDOWN, startValue)
	If Not slider.Pressed() Or slider.Value() <> startValue Then RuntimeError "Start of sweep"
	changes = 0
	For Local i:Int = 1 To 100
		Local expected:Int = startValue + i * stepValue
		Sample(EVENT_TOUCHMOVE, expected)
		ui.Present()
		If slider.Value() <> expected Then RuntimeError "Expected " + expected + " got " + slider.Value()
	Next
	Sample(EVENT_TOUCHUP, startValue + 100 * stepValue)
	If slider.Pressed() Or changes <> 100 Then RuntimeError "Incomplete sweep"
	Print "SWEEP,start=" + startValue + ",end=" + slider.Value() + ",changes=" + changes
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Then RuntimeError "Display initialization"
Local config:TGT1151Config = ESP32S31Korvo1GT1151Config()
config.orientation = panel.Orientation()
touch = TGT1151Touch.Create(config, False)
If Not touch Then RuntimeError "Touch initialization " + GT1151LastError()
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
theme.SetFont(Spleen5x8Font(), 4)
ui = TUIContext.Create(panel, theme)
input = TUITouchInput.Attach(ui, touch)
If Not input Then RuntimeError "Touch binding"
status = ui.Root().Label("Checking slider")
group = TUIRotatedGroup.Create(320, 48, theme)
group.SetSize(380, 330)
ui.Root().Add(group)
slider = group.Root().Slider(0, 100, 0)
slider.SetSize(320, 48)
slider.Style().SetPaddingEdges(0, 0, 0, 0)
slider.OnChange(Changed)
group.SetRotation(370)
ui.Present()
Sweep(0, 1)
Sweep(100, -1)
status.SetText("Drag 0 to 100 and back")
ui.Present()
If Not touch.StartEvents() Then RuntimeError "Touch polling"
live = True
Print "SLIDER,ready"
Local held:Int
While True
	PollSystem()
	ui.Present()
	If held <> slider.Pressed() Then
		held = slider.Pressed()
		Print "SLIDER,pressed=" + held + ",value=" + slider.Value() + ",ms=" + MilliSecs()
	End If
	Delay(5)
Wend
