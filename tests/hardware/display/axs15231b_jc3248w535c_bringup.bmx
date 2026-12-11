SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Displays.AXS15231B
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.QSPI
Import Embedded.System.Time

' The Guition enclosure exposes USB. The LCD signals are wired on the PCB.
Const BacklightPin:UInt = 1
If Not GPIOInit(BacklightPin) Or Not GPIOSetOutput(BacklightPin) Then ..
	RuntimeError "JC3248W535C backlight GPIO setup failed"

Local config:TAXS15231BConfig = TAXS15231BConfig.JC3248W535C()
Local bus:TQSPIBus = QSPIOpen(0, 47, 21, 48, 40, 39, 45, config.recommendedBusHz)
If Not bus Then RuntimeError "JC3248W535C QSPI setup failed"
Local display:TAXS15231BDisplay = TAXS15231BDisplay.Create(bus, config)
If Not display Or Not display.Initialize() Then RuntimeError "JC3248W535C LCD initialization failed"
Print "JC3248W535C AXS15231B initialized"

Local frame:TDisplayBuffer = display.CreateBuffer()
If Not frame Then RuntimeError "JC3248W535C RGB565 framebuffer allocation failed"
SetRenderTarget(frame, display)
SetFont(Spleen8x16Font())
Local colors:Int[] = [$ff0000, $00ff00, $0000ff, $ffffff, $000000]
Local labels:String[] = ["RED", "GREEN", "BLUE", "WHITE", "BLACK"]
For Local band:Int = 0 Until colors.length
	Local top:Int = band * 96
	SetColor(colors[band] Shr 16, (colors[band] Shr 8) & $ff, colors[band] & $ff)
	FillRect(0, top, GraphicsWidth(), 96)
	If band = 1 Or band = 3 Then
		SetColor(0, 0, 0)
	Else
		SetColor(255, 255, 255)
	End If
	DrawText(labels[band], 18, top + 39)
Next
SetColor(255, 255, 0)
DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
DrawRect(5, 5, GraphicsWidth() - 10, GraphicsHeight() - 10)
DrawText("JC3248W535C TOP", 18, 16)
DrawLine(-8, 55, 9, 55)
DrawLine(GraphicsWidth() - 10, 433, GraphicsWidth() + 8, 433)

If Present() <= 0 Then RuntimeError "JC3248W535C colour bars transfer failed"
If Not GPIOPut(BacklightPin, True) Then RuntimeError "JC3248W535C backlight enable failed"
Print "JC3248W535C colour bars presented: 320x480 RGB565, QSPI " + config.recommendedBusHz + " Hz"
While True
	SleepMilliseconds(1000)
Wend
