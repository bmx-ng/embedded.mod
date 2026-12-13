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

Local config:TSSD1680Config = TSSD1680Config.WeAct213BWR()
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
DrawRect(0, 0, 250, 122)
DrawText("TOP", 113, 9)
DrawText("WeAct 2.13in / SSD1680", 37, 26)
FillRect(14, 46, 70, 40)
DrawRect(90, 46, 70, 40)
DrawText("WHITE", 105, 58)
DrawText("250 x 122", 89, 94)
FillRect(-4, 48, 14, 4)
SetColor(255, 0, 0)
DrawRect(5, 5, 240, 112)
FillRect(166, 46, 70, 40)
FillRect(240, 78, 14, 4)
SetColor(255, 255, 255)
DrawText("BLACK", 29, 58)
DrawText("RED", 189, 58)

Print "SSD1680 WeAct 2.13-inch BWR diagnostic starting at " + actualRate + " Hz"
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
