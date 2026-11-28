SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Displays.GC9A01
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Local config:TGC9A01Config = TGC9A01Config.Round240x240()
?esp32
If Not SPIConfigurePins(SPIController0, 23, 19, 18) Then RuntimeError "SPI pins"
Const ChipSelectPin:UInt = 22
Const DataCommandPin:UInt = 21
?pico
If Not SPIConfigurePins(SPIController0, SPIUnavailablePin, 19, 18) Then RuntimeError "SPI pins"
Const ChipSelectPin:UInt = 17
Const DataCommandPin:UInt = 16
?
If Not SPIInit(SPIController0, config.recommendedBusHz) Then RuntimeError "SPI init"
Local display:TGC9A01Display = TGC9A01Display.Create(SPIController0, ChipSelectPin, DataCommandPin, 20, config)
If Not display Or Not display.Initialize() Then RuntimeError "GC9A01 init"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "GC9A01 framebuffer"
SetRenderTarget(frame, display)
SetColor(255, 0, 0)
FillRect(0, 0, 240, 60)
SetColor(0, 255, 0)
FillRect(0, 60, 240, 60)
SetColor(0, 0, 255)
FillRect(0, 120, 240, 60)
SetColor(255, 255, 255)
FillRect(0, 180, 240, 60)
SetColor(0, 0, 0)
FillRoundRect(36, 87, 168, 66, 8)
SetColor(255, 255, 0)
SetFont(Spleen8x16Font())
DrawText("BlitzMax", 88, 97)
DrawText("GC9A01 240x240", 64, 125)
If Present() <= 0 Then RuntimeError "GC9A01 presentation failed"
While True
	Print "GC9A01 diagnostic presented"
	SleepMilliseconds(1000)
Wend
