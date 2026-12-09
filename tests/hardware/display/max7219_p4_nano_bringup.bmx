SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "max7219_p4_nano_setup.bmx"

OpenMAX7219Strip()
SetClsColor(0, 0, 0)
Cls()
SetColor(255, 255, 255)
SetFont(Spleen5x8Font())
DrawText("1", 1, 0)
DrawText("2", 9, 0)
DrawText("3", 17, 0)
DrawText("4", 25, 0)
DrawLine(6, 0, 7, 0)
DrawLine(0, 7, 31, 7)
If Present() <= 0 Then RuntimeError "MAX7219 static presentation failed"
Print "MAX7219 diagnostic presented: 1 2 3 4 with underline"
While True
	SleepMilliseconds(1000)
Wend
