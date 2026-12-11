SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Displays.AXS15231B
Import Embedded.Graphics2D
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.QSPI

' The LCD signals are wired on the Guition board.
Const BacklightPin:UInt = 1

Function OpenJC3248W535CPanel(pixels:Byte Ptr = Null, doubleBuffered:Int = False, format:Int = DisplayPixelFormatRGB565)
	If Not GPIOInit(BacklightPin) Or Not GPIOSetOutput(BacklightPin) Then ..
		RuntimeError "JC3248W535C backlight GPIO setup failed"

	Local config:TAXS15231BConfig = TAXS15231BConfig.JC3248W535C()
	Local bus:TQSPIBus = QSPIOpen(0, 47, 21, 48, 40, 39, 45, config.recommendedBusHz)
	If Not bus Then RuntimeError "JC3248W535C QSPI setup failed"
	Local display:TAXS15231BDisplay = TAXS15231BDisplay.Create(bus, config, doubleBuffered)
	If Not display Or Not display.Initialize() Then RuntimeError "JC3248W535C LCD initialization failed"
	Print "JC3248W535C AXS15231B initialized"

	Local frame:TDisplayBuffer
	If pixels Then
		frame = TDisplayBuffer.CreateExternal(display.Width(), display.Height(), format, pixels)
	Else
		frame = display.CreateBuffer()
	End If
	If Not frame Then RuntimeError "JC3248W535C RGB565 framebuffer allocation failed"
	SetRenderTarget(frame, display)
	Print "JC3248W535C LCD ready: 320x480 RGB565, QSPI " + config.recommendedBusHz + " Hz"
End Function

Function EnableJC3248W535CBacklight()
	If Not GPIOPut(BacklightPin, True) Then RuntimeError "JC3248W535C backlight enable failed"
End Function
