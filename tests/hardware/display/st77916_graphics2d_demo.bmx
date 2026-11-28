SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI
Import Embedded.Graphics2D
Import Embedded.System.Time

Local config:TST77916Config = TST77916Config.HD18004C18()
?esp32
Local bus:TQSPIBus = QSPIOpen(0, 18, 19, 23, 2, 3, 22, config.recommendedBusHz)
?pico
Local bus:TQSPIBus = QSPIOpen(0, 14, 16, 17, 18, 19, 15, config.recommendedBusHz)
?
If Not bus Then RuntimeError "Unable to open QSPI"
Local display:TST77916Display = TST77916Display.Create(bus, config, 20)
If Not display Or Not display.Initialize() Then RuntimeError "Unable to initialize ST77916"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "Unable to allocate framebuffer"

SetRenderTarget(frame, display)
SetClsColor(0, 0, 0)
Cls()
SetColor(0, 180, 255)
DrawCircle(180, 180, 175)
SetColor(255, 255, 255)
SetFont(Spleen8x16Font())
DrawText("Graphics2D", 140, 44)
DrawText("ST77916 QSPI", 132, 300)
DrawRoundRect(53, 78, 254, 206, 8)
If Present() <= 0 Then RuntimeError "Initial presentation failed"
SetDirtyTracking(True)

Local x:Int = 100, y:Int = 120
Local dx:Int = 3, dy:Int = 2
Local frames:Int
Local measurementStart:ULong = MonotonicMilliseconds()
While True
	SetColor(0, 0, 0)
	FillCircle(x, y, 13)
	x :+ dx
	y :+ dy
	If x <= 70 Or x >= 290 Then dx = -dx
	If y <= 95 Or y >= 267 Then dy = -dy
	SetColor(255, 255, 0)
	FillCircle(x, y, 13)
	SetColor(255, 255, 255)
	FillCircle(x - 4, y - 4, 3)
	If PresentDirty() <= 0 Then RuntimeError "Dirty presentation failed"
	frames :+ 1
	Local now:ULong = MonotonicMilliseconds()
	If now - measurementStart >= 1000 Then
		Print "ST77916 animation FPS: " + frames
		frames = 0
		measurementStart = now
	End If
	SleepMilliseconds(16)
Wend
