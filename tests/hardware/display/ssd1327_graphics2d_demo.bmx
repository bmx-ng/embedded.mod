SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "ssd1327_p4_nano_setup.bmx"

OpenSSD1327Panel()
SetFont(Spleen5x8Font())
SetClsColor(0, 0, 0)
Cls()
SetColor(255, 255, 255)

DrawRect(0, 0, 128, 96)
DrawText("SSD1327 Graphics2D", 19, 7)
SetColor(119, 119, 119)
DrawRect(5, 21, 118, 67)
If Present() <= 0 Then RuntimeError "SSD1327 initial presentation failed"
SetDirtyTracking(True)

Const Radius:Int = 7
Local x:Int = 31
Local y:Int = 45
Local dx:Int = 2
Local dy:Int = 1
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, Radius)
	x :+ dx
	y :+ dy
	If x <= 13 Or x >= 113 Then dx = -dx
	If y <= 29 Or y >= 79 Then dy = -dy
	SetColor(102, 102, 102)
	FillCircle(x, y, Radius)
	SetColor(187, 187, 187)
	FillCircle(x - 1, y - 1, 5)
	SetColor(255, 255, 255)
	FillCircle(x - 2, y - 2, 2)
	If PresentDirty() <= 0 Then RuntimeError "SSD1327 dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "SSD1327 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
