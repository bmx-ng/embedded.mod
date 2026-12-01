SuperStrict

Framework BRL.StandardIO
Import BRL.Event
Import BRL.System
Import BRL.SystemDefault
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Touch.CST816
Import Embedded.Graphics2D
Import Embedded.Hardware.I2C
Import Embedded.System.Time
Import "st7789v2_p4_nano_setup.bmx"

' P1 header on the Waveshare ESP32-P4-NANO.
Const TouchSda:UInt = 7
Const TouchScl:UInt = 8
Const TouchReset:UInt = 4
Const TouchIrq:UInt = 5

Global Touch:TCST816Touch
Global needsPresent:Int

OpenST7789Panel()
SetFont(Spleen8x16Font())
DrawTargets()
If Present() <= 0 Then RuntimeError "Unable to present touch targets"
SetDirtyTracking(True)

If Not I2CConfigurePins(I2CController0, TouchSda, TouchScl, False) Then RuntimeError "Touch I2C pins"
If Not I2CInit(I2CController0, 100000) Then RuntimeError "Touch I2C init"
Touch = TCST816Touch.Create(I2CController0, TouchReset, TouchIrq, GraphicsWidth(), GraphicsHeight())
If Not Touch Then RuntimeError "Invalid CST816 configuration"
While Not Touch.Initialize()
	Local codecIdRegister:Byte = $fd
	Local codecId:Byte
	Local result:Int = I2CWriteReadTimeout(I2CController0, $18, Varptr codecIdRegister, 1, Varptr codecId, 1, 10000)
	Print "CST816 probe failed, chip ID " + Touch.ChipId() + "; onboard codec read " + result + ", ID " + Int(codecId)
	SetColor(255, 145, 85)
	DrawText("Touch probe retrying", 40, 250)
	If PresentDirty() < 0 Then RuntimeError "Touch status presentation failed"
	SleepMilliseconds(1500)
Wend
DrawTargets()
If PresentDirty() < 0 Then RuntimeError "Touch targets presentation failed"
Print "CST816 ready, chip ID " + Touch.ChipId() + ", firmware " + Touch.FirmwareRevision()
If Not Touch.StartEvents() Then RuntimeError "Unable to start CST816 events"
AddHook EmitEventHook, OnTouch

While True
	PollSystem()
	If needsPresent Then
		If PresentDirty() < 0 Then RuntimeError "Touch marker presentation failed"
		needsPresent = False
	End If
	SleepMilliseconds(2)
Wend

Function DrawTargets()
	SetClsColor(0, 0, 0)
	Cls()
	SetColor(120, 150, 170)
	DrawRect(20, 20, 200, 240)
	DrawText("CST816 touch", 72, 34)
	DrawText("Tap targets; drag", 52, 230)
	For Local y:Int = 76 To 204 Step 64
		For Local x:Int = 48 To 192 Step 72
			DrawCircle(x, y, 9)
		Next
	Next
End Function

Function OnTouch:Object(hookId:Int, data:Object, context:Object)
	Local event:TEvent = TEvent(data)
	If Not event Or event.source <> Touch Then Return data
	Local x:Int = (event.x * (GraphicsWidth() - 1) + 5000) / 10000
	Local y:Int = (event.y * (GraphicsHeight() - 1) + 5000) / 10000
	Select event.id
		Case EVENT_TOUCHDOWN
			DrawTargets()
			SetColor(255, 215, 0)
			FillCircle(x, y, 5)
			Print "Touch down " + x + "," + y
		Case EVENT_TOUCHMOVE
			SetColor(60, 200, 255)
			FillCircle(x, y, 3)
			Print "Touch move " + x + "," + y
		Case EVENT_TOUCHUP
			SetColor(80, 255, 100)
			DrawCircle(x, y, 7)
			Print "Touch up " + x + "," + y
		Default
			Return data
	End Select
	needsPresent = True
	Return data
End Function
