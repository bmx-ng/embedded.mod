SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.MAX7219
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI

' Waveshare ESP32-P4-NANO P1 header. Shift all three outputs to 5 V.
' GPIO23 is reserved for SPI receive but is left unwired.
Const Controller:Int = SPIController0
Const ClockPin:UInt = 20
Const TransmitPin:UInt = 21
Const ReceivePin:UInt = 23
Const ChipSelectPin:UInt = 22

Function OpenMAX7219Strip:TMAX7219Display()
	Local config:TMAX7219Config = TMAX7219Config.Grid(4, 1)
	config.recommendedBusHz = 250000
	' With the tested strip upright, DIN enters the rightmost tile.
	For Local index:Int = 0 Until config.tiles.length
		config.tiles[index].column = config.columns - 1 - index
	Next
	If Not SPIConfigurePins(Controller, ReceivePin, TransmitPin, ClockPin) Then ..
		RuntimeError "Unable to configure ESP32-P4 SPI"
	Local actualRate:UInt = SPIInit(Controller, config.recommendedBusHz)
	If Not actualRate Then RuntimeError "Unable to initialize ESP32-P4 SPI"

	Local display:TMAX7219Display = TMAX7219Display.Create(Controller, ChipSelectPin, config)
	If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize MAX7219"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Unable to allocate MAX7219 framebuffer"
	SetRenderTarget(frame, display)
	Print "MAX7219 32x8 matrix on ESP32-P4-NANO, SPI " + actualRate + " Hz"
	Return display
End Function
