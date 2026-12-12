SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.SSD1680
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI
Import Embedded.System.Time

' Nano P1. GPIO23 is required by the ESP32 SPI setup and left unwired.
Const Controller:Int = SPIController0
Const ClockPin:UInt = 20
Const TransmitPin:UInt = 21
Const ReceivePin:UInt = 23
Const ChipSelectPin:UInt = 22
Const DataCommandPin:UInt = 32
Const ResetPin:UInt = 33
Const BusyPin:UInt = 5

Local config:TSSD1680Config = TSSD1680Config.WeAct213BW()
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "SSD1680 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "SSD1680 SPI init"
Local display:TSSD1680Display = TSSD1680Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "SSD1680 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "SSD1680 framebuffer"

SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
' Two-pixel frames with equal spacing at all four edges.
For Local inset:Int = 0 To 1
	DrawRect(inset, inset, 250 - inset * 2, 122 - inset * 2)
	DrawRect(8 + inset, 8 + inset, 234 - inset * 2, 106 - inset * 2)
Next
' Matching teeth reveal missing scanlines on either long edge.
For Local i:Int = 0 To 2
	Local depth:Int = 4 + i
	FillRect(44 + 10 * i, 0, 5, depth)
	FillRect(44 + 10 * i, 122 - depth, 5, depth)
Next
DrawText("TOP", 113, 11)
DrawText("WeAct 2.13in / SSD1680", 37, 27)
FillRect(17, 49, 104, 36)
DrawRect(129, 49, 104, 36)
DrawText("WHITE", 161, 59)
SetColor(255, 255, 255)
DrawText("BLACK", 49, 59)
SetColor(0, 0, 0)
DrawText("250 x 122", 89, 93)
FillRect(-4, 51, 18, 5)
FillRect(236, 78, 18, 5)

Print "SSD1680 WeAct 2.13-inch BW diagnostic starting at " + actualRate + " Hz"
Local started:ULong = MonotonicMilliseconds()
Local result:Int = Present()
If result > 0 Then
	Print "SSD1680 diagnostic presented and sleeping in " + (MonotonicMilliseconds() - started) + " ms"
Else
	Print "SSD1680 diagnostic failed: " + display.LastError()
End If
' Leave the panel resting after a single update.
While True
	SleepMilliseconds(1000)
Wend
