SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "ssd1327_p4_nano_setup.bmx"

OpenSSD1327Panel()
SetFont(Spleen5x8Font())
SetClsColor(0, 0, 0)
Cls()
SetColor(255, 255, 255)

DrawRect(0, 0, 128, 96)
DrawRect(3, 3, 122, 90)
DrawText("TOP", 8, 6)
DrawText("Waveshare SSD1327", 21, 17)
DrawText("128x96 SPI - 16 greys", 13, 74)
DrawRect(7, 30, 114, 28)

For Local level:Int = 0 Until 16
	Local grey:Int = level * 17
	SetColor(grey, grey, grey)
	FillRect(8 + level * 7, 31, 7, 26)
Next

' Paired pixels alternate: the white stroke should be on the left of each tick.
For Local x:Int = 8 Until 120 Step 4
	SetColor(255, 255, 255)
	FillRect(x, 62, 1, 7)
	SetColor(85, 85, 85)
	FillRect(x + 1, 62, 1, 7)
Next

SetColor(170, 170, 170)
FillRect(-4, 24, 13, 5)
FillRect(119, 80, 13, 5)
If Present() <= 0 Then RuntimeError "SSD1327 diagnostic presentation failed"
Print "SSD1327 diagnostic presented"
While True
	SleepMilliseconds(1000)
Wend
