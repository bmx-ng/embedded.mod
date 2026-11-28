SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.JD9853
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
If Not display Or Not display.Initialize() Then RuntimeError "JD9853 initialization"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "Framebuffer allocation"
SetRenderTarget(frame, display)
SetClsColor(0, 0, 0)
Cls()
SetColor(0, 180, 255)
DrawRoundRect(5, 5, 230, 286, 44)
SetColor(255, 255, 255)
SetFont(Spleen8x16Font())
DrawText("Graphics2D", 80, 20)
DrawText("JD9853", 96, 264)
DrawRoundRect(19, 46, 202, 208, 8)
If Present() <= 0 Then RuntimeError "Initial presentation failed"
SetDirtyTracking(True)

Local x:Int = 70
Local y:Int = 85
Local dx:Int = 2
Local dy:Int = 2
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, 10)
	x :+ dx
	y :+ dy
	If x <= 33 Or x >= 207 Then dx = -dx
	If y <= 60 Or y >= 240 Then dy = -dy
	SetColor(255, 255, 0)
	FillCircle(x, y, 10)
	SetColor(255, 255, 255)
	FillCircle(x - 3, y - 3, 2)
	If PresentDirty() <= 0 Then RuntimeError "Dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "JD9853 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
