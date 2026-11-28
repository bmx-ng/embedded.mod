SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.GC9A01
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
If Not display Or Not display.Initialize() Then RuntimeError "GC9A01 initialization"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "Framebuffer allocation"
SetRenderTarget(frame, display)
SetClsColor(0, 0, 0)
Cls()
SetColor(0, 180, 255)
DrawCircle(120, 120, 116)
SetColor(255, 255, 255)
SetFont(Spleen8x16Font())
DrawText("Graphics2D", 80, 26)
DrawText("GC9A01", 96, 198)
DrawRoundRect(35, 49, 170, 139, 8)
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
	If x <= 47 Or x >= 192 Then dx = -dx
	If y <= 61 Or y >= 175 Then dy = -dy
	SetColor(255, 255, 0)
	FillCircle(x, y, 10)
	SetColor(255, 255, 255)
	FillCircle(x - 3, y - 3, 2)
	If PresentDirty() <= 0 Then RuntimeError "Dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "GC9A01 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
