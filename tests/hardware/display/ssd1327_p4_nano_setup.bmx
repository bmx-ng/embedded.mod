SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.SSD1327
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI

' Waveshare ESP32-P4-NANO P1 header. GPIO23 is reserved but left unwired.
Const Controller:Int = SPIController0
Const ClockPin:UInt = 20
Const TransmitPin:UInt = 21
Const ReceivePin:UInt = 23
Const ChipSelectPin:UInt = 22
Const DataCommandPin:UInt = 32
Const ResetPin:UInt = 33

Function OpenSSD1327Panel()
	Local config:TSSD1327Config = TSSD1327Config.Waveshare128x96()
	If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then ..
		RuntimeError "Unable to configure ESP32-P4 SPI"
	Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
	If Not actualRate Then RuntimeError "Unable to initialize ESP32-P4 SPI"

	Local display:TSSD1327Display = TSSD1327Display.Create(Controller, ..
		ChipSelectPin, DataCommandPin, ResetPin, config)
	If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize SSD1327"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Unable to allocate SSD1327 framebuffer"
	SetRenderTarget(frame, display)
	Print "SSD1327 Waveshare 128x96 on ESP32-P4-NANO, SPI " + actualRate + " Hz"
End Function
