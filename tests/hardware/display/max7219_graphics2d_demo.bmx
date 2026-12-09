SuperStrict

Framework BRL.StandardIO
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "max7219_p4_nano_setup.bmx"

OpenMAX7219Strip()
SetClsColor(0, 0, 0)
SetColor(255, 255, 255)

Local x:Int = 2
Local direction:Int = 1
While True
	Cls()
	DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
	FillRect(x, 3, 2, 2)
	If Present() <= 0 Then RuntimeError "MAX7219 animation presentation failed"
	x :+ direction
	If x = 1 Or x = GraphicsWidth() - 3 Then direction = -direction
	SleepMilliseconds(35)
Wend
