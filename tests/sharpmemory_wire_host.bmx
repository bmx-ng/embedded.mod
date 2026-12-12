SuperStrict
Framework BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.UI.Dashboard
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8

' run_partial_host.py inserts the production driver types in this translation unit.
Const SPIClockPolarity0:Int = 0, SPIClockPhase0:Int = 0, SPIBitOrderMSBFirst:Int = 0
Global capture:Byte[13000], used:Int, assertions:Int, selected:Int, failWrite:Int, writes:Int
Global now:ULong

Function SPIControllerCount:Int()
	Return 1
End Function
Function GPIOIsValid:Int(pin:UInt)
	Return True
End Function
Function GPIOIsOutputCapable:Int(pin:UInt)
	Return True
End Function
Function GPIOInit:Int(pin:UInt)
	Return True
End Function
Function GPIOSetOutput:Int(pin:UInt)
	Return True
End Function
Function GPIOPut(pin:UInt, level:Int)
	selected = level
	If level Then assertions :+ 1
End Function
Function SPIGetBaudrate:UInt(controller:Int)
	Return 1000000
End Function
Function SPISetFormat:Int(controller:Int, bits:Int, polarity:Int, phase:Int, order:Int)
	Return True
End Function
Function MonotonicMilliseconds:ULong()
	Return now
End Function
Function SleepMicroseconds(us:UInt)
End Function
Function SPIWriteBlocking:Int(controller:Int, p:Byte Ptr, length:Int)
	If Not selected Or used + length > capture.Length Then RuntimeError "Invalid SPI write"
	writes :+ 1
	If writes = failWrite Then Return 0
	MemCopy(Varptr capture[used], p, Size_T(length))
	used :+ length
	Return length
End Function

' DRIVER_TYPES

Function ResetCapture()
	used = 0
	assertions = 0
	writes = 0
	failWrite = 0
End Function

Local panel:TSharpMemoryDisplay = TSharpMemoryDisplay.Create(0, 22, TSharpMemoryConfig.Adafruit400x240())
If Not panel.Initialize() Then RuntimeError "Init"
Local frame:TDisplayBuffer = panel.CreateBuffer()
For Local i:Int = 0 Until frame.Size()
	frame.Pixels()[i] = Byte(i * 13 + i / 50)
Next
Local xs:Int[] = [1, 393, 12], ys:Int[] = [228, -4, 235]
Local ws:Int[] = [6, 20, 7], hs:Int[] = [11, 25, 15]
ResetCapture()
now = 500
failWrite = 2
If panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0], 3) > 0 Or selected Then RuntimeError "Short write"
ResetCapture()
If panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0], 3) <= 0 Then RuntimeError "Retry"
If used <> 2 + 33 * 52 Or assertions <> 1 Or selected Or capture[0] <> $c0 Or capture[used - 1] <> 0 Then RuntimeError "Frame"
Local pos:Int = 1
For Local row:Int = 0 Until 240
	If row >= 21 And row < 228 Then Continue
	Local address:Int
	For Local bit:Int = 0 Until 8
		address = address * 2 + (((row + 1) Shr bit) & 1)
	Next
	If capture[pos] <> address Or capture[pos + 51] Then RuntimeError "Row header or trailer"
	For Local i:Int = 0 Until 50
		If capture[pos + 1 + i] <> frame.Pixels()[row * 50 + i] Then RuntimeError "Row content"
	Next
	pos :+ 52
Next
ResetCapture()
If Not panel.ServiceVCOM() Or used Then RuntimeError "Premature VCOM"
now = 1000
If Not panel.ServiceVCOM() Or used <> 2 Or capture[0] <> 0 Then RuntimeError "Idle VCOM"
ResetCapture()
Local padded:Byte[110]
padded[55] = $a5
If panel.PresentRows(Varptr padded[0], 55, 238, 2) <= 0 Or capture[54] <> $a5 Then RuntimeError "Local stride"
ResetCapture()
ys[2] = 241
If panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0], 3) > 0 Or assertions Then RuntimeError "Invalid region"
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
theme.screen.background = 0
theme.label.foreground = $ffffff
Local ui:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(frame,panel,theme)
Local table:TUITable = TUITable.Create(3,[140,120,140],42)
ui.Root().Add(table)
table.SetCell(1,1,"19.8")
ResetCapture()
If ui.Present() <= 0 Then RuntimeError "Sharp initial table"
Local previous:TDisplayBuffer = panel.CreateBuffer()
For Local sample:Int = 0 Until 2
	MemCopy(previous.Pixels(),frame.Pixels(),Size_T(frame.Size()))
	ResetCapture()
	If sample = 0 Then table.SetCell(1,1,"20.1") Else table.SetAlarm(1,True)
	If ui.Present() <= 0 Then RuntimeError "Sharp table update"
	If used <> 42*52+2 Or assertions <> 1 Then RuntimeError "Sharp table row count"
	Local changed:Int
	For Local row:Int = 0 Until frame.Height()
		For Local col:Int = 0 Until frame.Stride()
			Local pos:Int = row*frame.Stride()+col
			If previous.Pixels()[pos] <> frame.Pixels()[pos] Then
				changed :+ 1
				Exit
			End If
		Next
	Next
	If changed < 1 Or changed > 42 Then RuntimeError "Mono1 table was not visible"
	Print "SHARP_TABLE,sample="+sample+",rows="+((used-2)/52)+",bytes="+used+",changed_rows="+changed
Next
Print "Sharp row packet tests: PASS"
