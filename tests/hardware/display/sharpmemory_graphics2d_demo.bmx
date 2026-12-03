SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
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

Const CounterWidth:Int = 55
Const CounterY:Int = 16
Local counterX:Int = GraphicsWidth() - CounterWidth - 12
SetFont(Spleen5x8Font())
DrawText("FPS --.-", counterX, CounterY)

Const Radius:Int = 12
Const FramePeriodUs:ULong = 16667
Local x:Int = 55
Local y:Int = 85
Local dx:Int = 3
Local dy:Int = 2
FillCircle(x, y, Radius)
If Present() <= 0 Then RuntimeError "SHARP Memory LCD initial presentation failed"
SetDirtyTracking(True)

Local frames:Int
Local displayedTenths:ULong = $ffffffff
Local measurementStart:ULong = MonotonicMicroseconds()
Local nextFrame:ULong = measurementStart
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
	nextFrame :+ FramePeriodUs
	' Give the ESP32 idle task time even when the remaining sleep is below one tick.
	Delay(0)
	Local now:ULong = MonotonicMicroseconds()
	If now < nextFrame Then
		SleepMicroseconds(nextFrame - now)
	Else
		nextFrame = now
	End If

	now = MonotonicMicroseconds()
	Local elapsed:ULong = now - measurementStart
	If elapsed >= 1000000 Then
		Local tenths:ULong = (ULong(frames) * 10000000 + elapsed / 2) / elapsed
		Local fps:String = (tenths / 10) + "." + (tenths Mod 10)
		Print "SHARP Memory LCD animation FPS: " + fps
		If tenths <> displayedTenths Then
			SetColor(255, 255, 255)
			FillRect(counterX, CounterY, CounterWidth, 8)
			SetColor(0, 0, 0)
			DrawText("FPS " + fps, counterX, CounterY)
			displayedTenths = tenths
		End If
		frames = 0
		measurementStart = now
	End If
Wend
