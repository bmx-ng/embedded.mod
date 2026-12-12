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
config.partialUpdates = True
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "SSD1683 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "SSD1683 SPI init"
Local display:TSSD1683Display = TSSD1683Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "SSD1683 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "SSD1683 framebuffer"

SetRenderTarget(frame, display)
SetDirtyTracking()
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 400, 300)
DrawRect(6, 6, 388, 288)
DrawText("SSD1683 PARTIAL REFRESH", 108, 34)
DrawRect(130, 78, 140, 144)
FillRect(30, 78, 70, 144)
DrawRect(300, 78, 70, 144)
DrawText("0 TO 9", 176, 248)
For Local digit:Int = 0 To 9
	SetColor(255, 255, 255)
	FillRect(162, 84, 76, 132)
	SetColor(0, 0, 0)
	DrawText(String(digit), 168, 86, 8)
	Local started:ULong = MonotonicMilliseconds()
	Local result:Int = PresentDirty()
	Local elapsed:ULong = MonotonicMilliseconds() - started
	If result <= 0 Then
		Print "SSD1683 failed: " + display.LastError()
		Exit
	End If
	Print "SSD1683 digit " + digit + " in " + elapsed + " ms"
	If digit < 9 And elapsed < 2000 Then SleepMilliseconds(UInt(2000 - elapsed))
Next
If display.DeepSleep() > 0 Then
	Print "SSD1683 sleeping"
Else
	Print "SSD1683 sleep failed: " + display.LastError()
End If
While True
	SleepMilliseconds(1000)
Wend
