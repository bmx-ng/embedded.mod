SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "gc9d01_p4_nano_setup.bmx"

OpenGC9D01Panel()
SetFont(Spleen5x8Font())
SetClsColor(0, 0, 0)
Cls()

SetColor(0, 185, 255)
DrawCircle(79, 79, 74)
DrawRect(29, 47, 102, 67)
SetColor(255, 255, 255)
DrawText("Graphics2D", 55, 28)
DrawText("GC9D01", 65, 125)
If Present() <= 0 Then RuntimeError "GC9D01 initial presentation failed"
SetDirtyTracking(True)

Const Radius:Int = 9
Local x:Int = 63
Local y:Int = 65
Local dx:Int = 2
Local dy:Int = 1
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, Radius)
	x :+ dx
	y :+ dy
	If x <= 41 Or x >= 117 Then dx = -dx
	If y <= 59 Or y >= 101 Then dy = -dy
	SetColor(255, 210, 0)
	FillCircle(x, y, Radius)
	SetColor(255, 255, 255)
	FillCircle(x - 2, y - 2, 3)
	If PresentDirty() <= 0 Then RuntimeError "GC9D01 dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "GC9D01 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
