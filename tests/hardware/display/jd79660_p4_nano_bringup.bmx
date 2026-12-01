SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.JD79660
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

Local config:TJD79660Config = TJD79660Config.Waveshare154G()
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "JD79660 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "JD79660 SPI init"
Local display:TJD79660Display = TJD79660Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "JD79660 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "JD79660 framebuffer"

SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 200, 200)
DrawRect(5, 5, 190, 190)
DrawText("1.54in PAPER (G)", 36, 16)
DrawText("200x200", 72, 166)

FillRect(14, 43, 82, 50)
DrawRect(104, 43, 82, 50)
DrawText("WHITE", 125, 61)
SetColor(255, 255, 255)
DrawText("BLACK", 35, 61)

SetColor(255, 0, 0)
FillRect(14, 103, 82, 50)
SetColor(255, 255, 0)
FillRect(104, 103, 82, 50)
SetColor(0, 0, 0)
DrawText("YELLOW", 121, 121)
SetColor(255, 255, 255)
DrawText("RED", 43, 121)

' The different heights distinguish left and right and exercise edge clipping.
SetColor(0, 0, 0)
FillRect(-4, 104, 12, 4)
FillRect(192, 137, 12, 4)

Print "JD79660 1.54-inch (G) V1 diagnostic starting at " + actualRate + " Hz"
Local started:ULong = MonotonicMilliseconds()
Local result:Int = Present()
If result > 0 Then
	Print "JD79660 diagnostic presented and sleeping in " + (MonotonicMilliseconds() - started) + " ms"
Else
	Print "JD79660 diagnostic failed: " + display.LastError()
End If
' Leave the panel resting after a single update.
While True
	SleepMilliseconds(1000)
Wend
