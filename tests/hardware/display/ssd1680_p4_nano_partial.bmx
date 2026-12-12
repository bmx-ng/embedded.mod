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
config.partialUpdates = True
If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then RuntimeError "SSD1680 SPI pins"
Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
If Not actualRate Then RuntimeError "SSD1680 SPI init"
Local display:TSSD1680Display = TSSD1680Display.Create(Controller, ChipSelectPin, ..
	DataCommandPin, ResetPin, BusyPin, config)
If Not display Or Not display.Initialize() Then RuntimeError "SSD1680 GPIO or SPI format"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "SSD1680 framebuffer"

SetRenderTarget(frame, display)
SetDirtyTracking()
SetFont(Spleen8x16Font())
SetClsColor(255, 255, 255)
Cls()
SetColor(0, 0, 0)
DrawRect(0, 0, 250, 122)
DrawRect(4, 4, 242, 114)
DrawText("SSD1680 PARTIAL REFRESH", 33, 8)
DrawRect(89, 25, 72, 72)
FillRect(20, 25, 50, 72)
DrawRect(180, 25, 50, 72)
DrawText("0 TO 9", 101, 99)
For Local digit:Int = 0 To 9
	SetColor(255, 255, 255)
	FillRect(105, 27, 40, 68)
	SetColor(0, 0, 0)
	DrawText(String(digit), 109, 29, 4)
	Local started:ULong = MonotonicMilliseconds()
	Local result:Int = PresentDirty()
	Local elapsed:ULong = MonotonicMilliseconds() - started
	If result <= 0 Then
		Print "SSD1680 failed: " + display.LastError()
		Exit
	End If
	Print "SSD1680 digit " + digit + " in " + elapsed + " ms"
	If digit = 0 Then
		SleepMilliseconds(1500)
	ElseIf digit < 9 And elapsed < 2000 Then
		SleepMilliseconds(UInt(2000 - elapsed))
	End If
Next
If display.DeepSleep() > 0 Then
	Print "SSD1680 sleeping"
Else
	Print "SSD1680 sleep failed: " + display.LastError()
End If
While True
	SleepMilliseconds(1000)
Wend
