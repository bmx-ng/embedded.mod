SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "ssd1309_p4_nano_setup.bmx"

OpenSSD1309Panel()
SetFont(Spleen5x8Font())
SetClsColor(0, 0, 0)
Cls()
SetColor(255, 255, 255)

DrawRect(0, 0, 128, 64)
DrawText("SSD1309 Graphics2D", 19, 51)
DrawRect(5, 2, 118, 44)
If Present() <= 0 Then RuntimeError "SSD1309 initial presentation failed"
SetDirtyTracking(True)

Const Radius:Int = 4
Local x:Int = 30
Local y:Int = 30
Local dx:Int = 2
Local dy:Int = 1
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, Radius)
	x :+ dx
	y :+ dy
	If x <= 10 Or x >= 116 Then dx = -dx
	If y <= 7 Or y >= 40 Then dy = -dy
	SetColor(255, 255, 255)
	FillCircle(x, y, Radius)
	If PresentDirty() <= 0 Then RuntimeError "SSD1309 dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "SSD1309 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
