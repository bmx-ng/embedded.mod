SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.ST7789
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

Function OpenST7789Panel()
	Local config:TST7789Config = TST7789Config.WaveshareTouch240x280()
	If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then ..
		RuntimeError "Unable to configure ESP32-P4 SPI"
	Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
	If Not actualRate Then RuntimeError "Unable to initialize ESP32-P4 SPI"

	Local display:TST7789Display = TST7789Display.CreateFromConfig(Controller, ..
		ChipSelectPin, DataCommandPin, ResetPin, config)
	If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize ST7789"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Unable to allocate ST7789 framebuffer"
	SetRenderTarget(frame, display)
	Print "ST7789V2 Waveshare Touch LCD 240x280 on ESP32-P4-NANO, SPI " + actualRate + " Hz"
End Function
