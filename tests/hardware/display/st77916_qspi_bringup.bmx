SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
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
Print "ST77916 initialized"
Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "ST77916 framebuffer allocation failed"
SetRenderTarget(frame, display)
SetColor(255, 0, 0)
FillRect(0, 0, 360, 90)
SetColor(0, 255, 0)
FillRect(0, 90, 360, 90)
SetColor(0, 0, 255)
FillRect(0, 180, 360, 90)
SetColor(255, 255, 255)
FillRect(0, 270, 360, 90)
If Present() <= 0 Then RuntimeError "ST77916 presentation failed"
Local pixelFormat:Byte
If Not display.ReadRegister($0c, Varptr pixelFormat, 1) Then RuntimeError "ST77916 register read failed"
Print "ST77916 pixel format: " + Int(pixelFormat)
If pixelFormat <> $55 Then RuntimeError "ST77916 unexpected pixel format"
Local expected:Int[] = [$f800, $07e0, $001f, $ffff]
While True
	Local passed:Int = True
	For Local band:Int = 0 Until 4
		Local columns:Byte[] = [Byte(0), Byte(160), Byte(0), Byte(167)]
		Local row:Int = 45 + band * 90
		Local rows:Byte[] = [Byte(row Shr 8), Byte(row), Byte((row + 7) Shr 8), Byte(row + 7)]
		If Not bus.Write($02, $2a00, Varptr columns[0], 4, False) Then RuntimeError "Column address"
		If Not bus.Write($02, $2b00, Varptr rows[0], 4, False) Then RuntimeError "Row address"
		Local sample:Byte[4]
		If Not display.ReadRegister($2e, Varptr sample[0], 4) Then RuntimeError "GRAM read"
		Local first:Int = (Int(sample[0]) & $ff) Shl 8 | (Int(sample[1]) & $ff)
		If first <> expected[band] Then
			Print "Band " + band + " mismatch: expected " + expected[band] + ", read " + first
			passed = False
		End If
	Next
	If passed Then Print "ST77916 RGB565 colour-band readback passed"
	SleepMilliseconds(1000)
Wend
