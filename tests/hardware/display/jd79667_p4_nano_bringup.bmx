SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.JD79667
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

Local config:TJD79667Config = TJD79667Config.WeAct29FourColour()
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "JD79667 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "JD79667 SPI init"
Local display:TJD79667Display = TJD79667Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "JD79667 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "JD79667 framebuffer"

SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 384, 168)
DrawRect(5, 5, 374, 158)
DrawText("TOP", 180, 10)
DrawText("WeAct 2.9in / JD79667", 108, 30)
FillRect(17, 57, 80, 64)
DrawRect(107, 57, 80, 64)
DrawText("WHITE", 127, 81)
SetColor(255, 255, 0)
FillRect(197, 57, 80, 64)
SetColor(255, 0, 0)
FillRect(287, 57, 80, 64)
SetColor(255, 255, 255)
DrawText("BLACK", 37, 81)
DrawText("RED", 315, 81)
SetColor(0, 0, 0)
DrawText("YELLOW", 213, 81)
DrawText("384 x 168", 156, 134)
FillRect(-4, 63, 16, 5)
FillRect(372, 110, 16, 5)

Print "JD79667 WeAct 2.9-inch 4C diagnostic starting at " + actualRate + " Hz"
Local started:ULong = MonotonicMilliseconds()
Local result:Int = Present()
If result > 0 Then
	Print "JD79667 diagnostic presented and sleeping in " + (MonotonicMilliseconds() - started) + " ms"
Else
	Print "JD79667 diagnostic failed: " + display.LastError()
End If
' Leave the panel resting after a single update.
While True
	SleepMilliseconds(1000)
Wend
