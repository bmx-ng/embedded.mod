SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.SSD1683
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

Local config:TSSD1683Config = TSSD1683Config.WeAct42BW()
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "SSD1683 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "SSD1683 SPI init"
Local display:TSSD1683Display = TSSD1683Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "SSD1683 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "SSD1683 framebuffer"

SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 400, 300)
DrawRect(6, 6, 388, 288)
DrawText("TOP", 188, 16)
DrawText("WeAct Studio 4.2in  /  SSD1683", 80, 42)
FillRect(28, 80, 166, 100)
DrawRect(206, 80, 166, 100)
DrawText("WHITE", 269, 122)
SetColor(255, 255, 255)
DrawText("BLACK", 91, 122)

' Alternating fine lines expose byte boundaries and bit order.
SetColor(0, 0, 0)
For Local i:Int = 0 Until 344 Step 2
	FillRect(28 + i, 202, 1, 24)
Next
DrawText("400 x 300", 164, 250)
FillRect(-4, 100, 18, 6)
FillRect(386, 156, 18, 6)

Print "SSD1683 WeAct 4.2-inch BW diagnostic starting at " + actualRate + " Hz"
Local started:ULong = MonotonicMilliseconds()
Local result:Int = Present()
If result > 0 Then
	Print "SSD1683 diagnostic presented and sleeping in " + (MonotonicMilliseconds() - started) + " ms"
Else
	Print "SSD1683 diagnostic failed: " + display.LastError()
End If
' Leave the panel resting after a single update.
While True
	SleepMilliseconds(1000)
Wend
