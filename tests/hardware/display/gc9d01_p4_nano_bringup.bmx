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

SetColor(255, 255, 255)
DrawCircle(79, 79, 74)
DrawText("GC9D01", 65, 28)
DrawText("160x160", 62, 121)

SetColor(255, 0, 0)
FillRect(24, 45, 112, 17)
SetColor(0, 255, 0)
FillRect(24, 62, 112, 17)
SetColor(0, 0, 255)
FillRect(24, 79, 112, 17)
SetColor(255, 255, 255)
FillRect(24, 96, 112, 17)
DrawText("R", 77, 49)
DrawText("G", 77, 66)
DrawText("B", 77, 83)
SetColor(0, 0, 0)
DrawText("W", 77, 100)

' These marks cross the raster edges at the widest part of the round panel.
SetColor(255, 210, 0)
FillRect(-4, 78, 18, 4)
FillRect(146, 78, 18, 4)

If Present() <= 0 Then RuntimeError "GC9D01 diagnostic presentation failed"
Print "GC9D01 diagnostic presented"
While True
	SleepMilliseconds(1000)
Wend
