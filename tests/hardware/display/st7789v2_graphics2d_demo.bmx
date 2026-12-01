SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "st7789v2_p4_nano_setup.bmx"

OpenST7789Panel()
SetClsColor(0, 0, 0)
Cls()
SetColor(0, 180, 255)
DrawRoundRect(5, 5, 230, 270, 44)
SetColor(255, 255, 255)
SetFont(Spleen8x16Font())
DrawText("Graphics2D", 80, 20)
DrawText("ST7789V2", 88, 252)
DrawRoundRect(19, 46, 202, 196, 8)
If Present() <= 0 Then RuntimeError "Initial presentation failed"
SetDirtyTracking(True)

Local x:Int = 70
Local y:Int = 85
Local dx:Int = 2
Local dy:Int = 2
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, 10)
	x :+ dx
	y :+ dy
	If x <= 33 Or x >= 207 Then dx = -dx
	If y <= 60 Or y >= 228 Then dy = -dy
	SetColor(255, 255, 0)
	FillCircle(x, y, 10)
	SetColor(255, 255, 255)
	FillCircle(x - 3, y - 3, 2)
	If PresentDirty() <= 0 Then RuntimeError "Dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "ST7789V2 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
