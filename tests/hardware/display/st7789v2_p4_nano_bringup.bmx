SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "st7789v2_p4_nano_setup.bmx"

OpenST7789Panel()

Local width:Int = GraphicsWidth()
Local height:Int = GraphicsHeight()
Local band:Int = height / 4

SetColor(255, 0, 0)
FillRect(0, 0, width, band)
SetColor(0, 255, 0)
FillRect(0, band, width, band)
SetColor(0, 0, 255)
FillRect(0, band * 2, width, band)
SetColor(255, 255, 255)
FillRect(0, band * 3, width, height - band * 3)

' The outer border should reach all four edges apart from the rounded corners.
SetColor(255, 255, 0)
DrawRect(0, 0, width, height)
' Inset the square reference border beyond the physical rounded corners.
Const BorderInset:Int = 20
DrawRect(BorderInset, BorderInset, width - 2 * BorderInset, height - 2 * BorderInset)

' These marks cross opposite edges and should stop cleanly at the border.
SetColor(0, 0, 0)
FillRect(-6, 100, 15, 8)
FillRect(width - 9, 172, 15, 8)
FillRoundRect(36, 109, 168, 62, 8)
SetColor(255, 255, 0)
SetFont(Spleen8x16Font())
DrawText("BlitzMax", 88, 119)
DrawText("ST7789V2 240x280", 60, 145)

If Present() <= 0 Then RuntimeError "ST7789V2 diagnostic presentation failed"
Print "ST7789V2 diagnostic presented"
While True
	SleepMilliseconds(1000)
Wend
