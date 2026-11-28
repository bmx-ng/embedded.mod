SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Displays.JD9853
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Local config:TJD9853Config = TJD9853Config.Panel240x296()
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
Local display:TJD9853Display = TJD9853Display.Create(SPIController0, ChipSelectPin, DataCommandPin, 20, config)
If Not display Or Not display.Initialize() Then RuntimeError "JD9853 init"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "JD9853 framebuffer"
SetRenderTarget(frame, display)
SetColor(255, 0, 0)
FillRect(0, 0, 240, 74)
SetColor(0, 255, 0)
FillRect(0, 74, 240, 74)
SetColor(0, 0, 255)
FillRect(0, 148, 240, 74)
SetColor(255, 255, 255)
FillRect(0, 222, 240, 74)
SetColor(255, 255, 0)
DrawRect(0, 0, 240, 296)
SetColor(0, 0, 0)
FillRoundRect(36, 115, 168, 66, 8)
SetColor(255, 255, 0)
SetFont(Spleen8x16Font())
DrawText("BlitzMax", 88, 125)
DrawText("JD9853 240x296", 64, 153)
If Present() <= 0 Then RuntimeError "JD9853 presentation failed"
While True
	Print "JD9853 diagnostic presented"
	SleepMilliseconds(1000)
Wend
