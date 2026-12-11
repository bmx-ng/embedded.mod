SuperStrict

Framework BRL.StandardIO
Import BRL.Event
Import BRL.System
Import BRL.SystemDefault
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Touch.AXS15231B
Import Embedded.Graphics2D
Import Embedded.Hardware.I2C
Import Embedded.System.Time
Import "axs15231b_jc3248w535c_setup.bmx"
Import "axs15231b_framebuffer.c"

Extern "C"
	Function AllocatePSRAMFrame:Byte Ptr() = "bmx_jc3248w535c_allocate_frame"
End Extern

Const TouchSDA:UInt = 4
Const TouchSCL:UInt = 8

Global touch:TAXS15231BTouch
Global needsPresent:Int

Local framebuffer:Byte Ptr = AllocatePSRAMFrame()
If Not framebuffer Then RuntimeError "JC3248W535C PSRAM framebuffer allocation failed"
OpenJC3248W535CPanel(framebuffer, True, DisplayPixelFormatRGB565BE)
SetFont(Spleen8x16Font())

If Not I2CConfigurePins(I2CController0, TouchSDA, TouchSCL, True) Then RuntimeError "Touch I2C pins failed"
If Not I2CInit(I2CController0, I2CSpeedFast) Then RuntimeError "Touch I2C setup failed"
touch = TAXS15231BTouch.Create(I2CController0, GraphicsWidth(), GraphicsHeight())
If Not touch Then RuntimeError "Touch geometry failed"

DrawTargets()
SetColor(255, 175, 65)
DrawText("Checking touch...", 92, 441)
If Present() <= 0 Then RuntimeError "Unable to present touch targets"
EnableJC3248W535CBacklight()

While Not touch.Initialize()
	Print "JC3248W535C touch: no report from I2C address 0x3B, retrying"
	SleepMilliseconds(1000)
Wend
Print "JC3248W535C touch ready: AXS15231B I2C 0x3B, SDA 4, SCL 8"
DrawTargets()
If Present() <= 0 Then RuntimeError "Unable to present ready touch targets"
If Not touch.StartEvents() Then RuntimeError "Unable to start AXS15231B touch events"
AddHook EmitEventHook, OnTouch

While True
	PollSystem()
	If needsPresent Then
		If Present() <= 0 Then RuntimeError "Touch marker presentation failed"
		needsPresent = False
	End If
	SleepMilliseconds(12)
Wend

Function DrawTargets()
	SetClsColor(0, 0, 0)
	Cls()
	SetColor(80, 190, 255)
	DrawRect(18, 49, 284, 380)
	For Local y:Int = 84 To 396 Step 156
		For Local x:Int = 48 To 272 Step 112
			DrawCircle(x, y, 12)
		Next
	Next
	SetColor(255, 255, 255)
	DrawText("JC3248W535C touch", 96, 19)
	DrawText("Tap targets, then drag", 72, 441)
End Function

Function OnTouch:Object(hookId:Int, data:Object, context:Object)
	Local event:TEvent = TEvent(data)
	If Not event Or event.source <> touch Then Return data
	Local x:Int = (event.x * (GraphicsWidth() - 1) + 5000) / 10000
	Local y:Int = (event.y * (GraphicsHeight() - 1) + 5000) / 10000
	Select event.id
		Case EVENT_TOUCHDOWN
			DrawTargets()
			SetColor(255, 215, 0)
			FillCircle(x, y, 6)
			Print "Touch down " + x + "," + y
		Case EVENT_TOUCHMOVE
			SetColor(255, 215, 0)
			FillCircle(x, y, 3)
		Case EVENT_TOUCHUP
			SetColor(100, 255, 120)
			DrawCircle(x, y, 8)
			Print "Touch up " + x + "," + y
		Default
			Return data
	End Select
	needsPresent = True
	Return data
End Function
