SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.SharpMemory
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI

' Waveshare ESP32-P4-NANO P1 header. GPIO23 is reserved but left unwired.
Const Controller:Int = SPIController0
Const ClockPin:UInt = 20
Const TransmitPin:UInt = 21
Const ReceivePin:UInt = 23
Const ChipSelectPin:UInt = 22

Function OpenSharpMemoryPanel:TSharpMemoryDisplay()
	Local config:TSharpMemoryConfig = TSharpMemoryConfig.Adafruit400x240()
	If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then ..
		RuntimeError "Unable to configure ESP32-P4 SPI"
	Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
	If Not actualRate Then RuntimeError "Unable to initialize ESP32-P4 SPI"

	Local display:TSharpMemoryDisplay = TSharpMemoryDisplay.Create(Controller, ChipSelectPin, config)
	If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize SHARP Memory LCD"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Unable to allocate SHARP Memory LCD framebuffer"
	SetRenderTarget(frame, display)
	Print "Adafruit SHARP Memory LCD 400x240 on ESP32-P4-NANO, SPI " + actualRate + " Hz"
	Return display
End Function
