SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "sharpmemory_p4_nano_setup.bmx"

Local display:TSharpMemoryDisplay = OpenSharpMemoryPanel()
SetClsColor(255, 255, 255)
Cls()

SetColor(0, 0, 0)
DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
DrawRect(16, 56, GraphicsWidth() - 32, 144)
SetFont(Spleen8x16Font())
DrawText("SHARP Memory LCD", 136, 22)
DrawText("Graphics2D row updates", 112, 212)

Const Radius:Int = 12
Local x:Int = 55
Local y:Int = 85
Local dx:Int = 3
Local dy:Int = 2
FillCircle(x, y, Radius)
If Present() <= 0 Then RuntimeError "SHARP Memory LCD initial presentation failed"
SetDirtyTracking(True)

Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(255, 255, 255)
	FillCircle(x, y, Radius)
	x :+ dx
	y :+ dy
	If x <= 31 Or x >= 369 Then dx = -dx
	If y <= 71 Or y >= 185 Then dy = -dy
	SetColor(0, 0, 0)
	FillCircle(x, y, Radius)
	SetColor(255, 255, 255)
	FillCircle(x - 3, y - 3, 3)
	If PresentDirty() <= 0 Then RuntimeError "SHARP Memory LCD dirty presentation failed"
	If Not display.ServiceVCOM() Then RuntimeError "SHARP Memory LCD VCOM service failed"

	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "SHARP Memory LCD animation FPS: " + (ULong(frames) * 1000 / (now - measurementStart))
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
