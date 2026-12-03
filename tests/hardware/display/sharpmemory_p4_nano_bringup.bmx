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
DrawRect(10, 10, GraphicsWidth() - 20, GraphicsHeight() - 20)
FillRect(21, 21, 24, 16)
DrawLine(-20, 84, 30, 84)
DrawLine(GraphicsWidth() - 31, 158, GraphicsWidth() + 20, 158)

SetFont(Spleen8x16Font())
DrawText("TOP", 188, 20)
DrawText("SHARP Memory LCD", 136, 72)
DrawText("Adafruit 4694 / 400 x 240", 100, 96)
DrawText("ESP32-P4-NANO", 148, 120)

For Local x:Int = 120 Until 280 Step 2
	DrawLine(x, 160, x, 184)
Next
FillRect(153, 194, 32, 20)
DrawRect(214, 194, 32, 20)

If Present() <= 0 Then RuntimeError "SHARP Memory LCD initial presentation failed"
Print "SHARP Memory LCD static diagnostic presented"
While True
	If Not display.ServiceVCOM() Then RuntimeError "SHARP Memory LCD VCOM service failed"
	SleepMilliseconds(50)
Wend
