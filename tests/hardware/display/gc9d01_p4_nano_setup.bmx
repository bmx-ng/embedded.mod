SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.GC9D01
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

Function OpenGC9D01Panel()
	Local config:TGC9D01Config = TGC9D01Config.Waveshare160x160()
	If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then ..
		RuntimeError "Unable to configure ESP32-P4 SPI"
	Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
	If Not actualRate Then RuntimeError "Unable to initialize ESP32-P4 SPI"

	Local display:TGC9D01Display = TGC9D01Display.Create(Controller, ..
		ChipSelectPin, DataCommandPin, ResetPin, config)
	If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize GC9D01"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Unable to allocate GC9D01 framebuffer"
	SetRenderTarget(frame, display)
	Print "GC9D01 Waveshare 160x160 on ESP32-P4-NANO, SPI " + actualRate + " Hz"
End Function
