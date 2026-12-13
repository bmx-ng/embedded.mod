SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.JD79661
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

Local config:TJD79661Config = TJD79661Config.Waveshare29G()
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "JD79661 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "JD79661 SPI init"
Local display:TJD79661Display = TJD79661Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "JD79661 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "JD79661 framebuffer"

SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 296, 128)
DrawRect(5, 5, 286, 118)
DrawText("TOP", 136, 9)
DrawText("Waveshare 2.9in (G) / JD79661", 32, 26)
FillRect(15, 48, 62, 44)
DrawRect(83, 48, 62, 44)
DrawText("WHITE", 94, 62)
SetColor(255, 255, 0)
FillRect(151, 48, 62, 44)
SetColor(255, 0, 0)
FillRect(219, 48, 62, 44)
SetColor(255, 255, 255)
DrawText("BLACK", 26, 62)
DrawText("RED", 238, 62)
SetColor(0, 0, 0)
DrawText("YELLOW", 158, 62)
DrawText("296 x 128", 112, 99)
FillRect(-4, 52, 15, 5)
FillRect(285, 83, 15, 5)

Print "JD79661 Waveshare 2.9-inch (G) diagnostic starting at " + actualRate + " Hz"
Local started:ULong = MonotonicMilliseconds()
Local result:Int = Present()
If result > 0 Then
	Print "JD79661 diagnostic presented and sleeping in " + (MonotonicMilliseconds() - started) + " ms"
Else
	Print "JD79661 diagnostic failed: " + display.LastError()
End If
' Leave the panel resting after a single update.
While True
	SleepMilliseconds(1000)
Wend
