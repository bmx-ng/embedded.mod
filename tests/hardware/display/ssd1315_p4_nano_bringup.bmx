SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "ssd1315_p4_nano_setup.bmx"

OpenSSD1315Panel()
SetFont(Spleen5x8Font())
SetClsColor(0, 0, 0)
Cls()
SetColor(255, 255, 255)

DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
DrawRect(3, 3, GraphicsWidth() - 6, GraphicsHeight() - 6)
DrawText("TOP", 8, 6)
DrawText("Waveshare SSD1315", 21, 22)
DrawText("128x64 SPI", 39, 34)
DrawText("BOTTOM", 90, 50)

' These marks intentionally extend past opposite edges.
FillRect(-4, 24, 13, 7)
FillRect(119, 41, 13, 7)
If Present() <= 0 Then RuntimeError "SSD1315 diagnostic presentation failed"
Print "SSD1315 diagnostic presented"
While True
	SleepMilliseconds(1000)
Wend
