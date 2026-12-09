SuperStrict

Framework BRL.StandardIO
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "max7219_p4_nano_setup.bmx"

OpenMAX7219Strip()
SetClsColor(0, 0, 0)
SetColor(255, 255, 255)

Const SquareSize:Int = 2
Const VerticalStepFrames:Int = 3
Local rightEdge:Int = GraphicsWidth() - SquareSize - 1
Local bottomEdge:Int = GraphicsHeight() - SquareSize - 1
Local x:Int = 2
Local y:Int = 3
Local dx:Int = 1
Local dy:Int = 1
Local verticalFrames:Int
While True
	Cls()
	DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
	FillRect(x, y, SquareSize, SquareSize)
	If Present() <= 0 Then RuntimeError "MAX7219 animation presentation failed"
	x :+ dx
	If x = 1 Or x = rightEdge Then dx = -dx
	verticalFrames :+ 1
	If verticalFrames = VerticalStepFrames Then
		verticalFrames = 0
		y :+ dy
		If y = 1 Or y = bottomEdge Then dy = -dy
	End If
	SleepMilliseconds(35)
Wend
