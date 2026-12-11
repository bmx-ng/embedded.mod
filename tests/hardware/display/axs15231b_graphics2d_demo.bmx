SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "axs15231b_jc3248w535c_setup.bmx"
Import "axs15231b_framebuffer.c"

Extern "C"
	Function AllocatePSRAMFrame:Byte Ptr() = "bmx_jc3248w535c_allocate_frame"
End Extern

Local framebuffer:Byte Ptr = AllocatePSRAMFrame()
If Not framebuffer Then RuntimeError "JC3248W535C PSRAM framebuffer allocation failed"
OpenJC3248W535CPanel(framebuffer, True, DisplayPixelFormatRGB565BE)
SetFont(Spleen8x16Font())
SetClsColor(0, 0, 0)
Cls()
SetColor(0, 200, 255)
DrawRect(16, 52, 288, 396)
SetColor(255, 255, 255)
DrawText("JC3248W535C", 116, 20)
DrawText("Dirty draw / full QSPI", 72, 457)

Const Radius:Int = 20
Const LeftLimit:Int = 40
Const RightLimit:Int = 280
Const TopLimit:Int = 76
Const BottomLimit:Int = 424
Local x:Int = 88
Local y:Int = 112
Local dx:Int = 4
Local dy:Int = 3
Local frames:Int
Local backlightEnabled:Int
Local started:ULong = MonotonicMilliseconds()

While True
	SetColor(255, 205, 0)
	FillCircle(x, y, Radius)
	SetColor(255, 255, 255)
	FillCircle(x - 6, y - 6, 4)
	If Present() <= 0 Then RuntimeError "JC3248W535C animation presentation failed"
	frames :+ 1
	If Not backlightEnabled Then
		EnableJC3248W535CBacklight()
		backlightEnabled = True
	End If

	' Only the ball area changes. Its bounding box stays inside the fixed frame.
	SetColor(0, 0, 0)
	FillRect(x - Radius, y - Radius, Radius * 2 + 1, Radius * 2 + 1)
	x :+ dx
	y :+ dy
	If x <= LeftLimit Or x >= RightLimit Then dx = -dx
	If y <= TopLimit Or y >= BottomLimit Then dy = -dy

	Local now:ULong = MonotonicMilliseconds()
	Local elapsed:ULong = now - started
	If elapsed >= 2000 Then
		Local tenths:ULong = (ULong(frames) * 10000 + elapsed / 2) / elapsed
		Print "JC3248W535C animation FPS: " + (tenths / 10) + "." + (tenths Mod 10)
		frames = 0
		started = now
	End If
	Delay(0)
Wend
