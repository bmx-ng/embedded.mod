SuperStrict
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI

Function NextWord:UInt(state:UInt Var)
	state :~ state Shl 13
	state :~ state Shr 17
	state :~ state Shl 5
	Return state & $ffff
End Function

Function WritePattern(panel:TST77916Display, state:UInt)
	Local strip:TDisplayBuffer = TDisplayBuffer.Create(360, 36, panel.PreferredPixelFormat())
	If Not strip Then RuntimeError "Pattern strip allocation"
	For Local y:Int = 0 Until 360 Step 36
		Local dst:Short Ptr = Short Ptr(strip.Pixels())
		For Local i:Int = 0 Until 360 * 36
			Local value:UInt = NextWord(state)
			If strip.Format() = DisplayPixelFormatRGB565BE Then value = (value Shr 8) | (value Shl 8)
			dst[i] = Short(value)
		Next
		If panel.BeginLocalRegion(strip, 0, y, 360, 36) <= 0 Or panel.FinishLocalRegion() <= 0 Then RuntimeError "Pattern transfer"
	Next
End Function

Function CheckPattern:Int(bus:TQSPIBus, state:UInt)
	Local columns:Byte[] = [Byte(0), Byte(0), Byte(1), Byte(103)]
	Local rows:Byte[4], data:Byte[720]
	If Not bus.Write($02, $2a00, Varptr columns[0], 4, False) Then Return -1
	Local errors:Int
	For Local y:Int = 0 Until 360
		rows[0] = Byte(y Shr 8)
		rows[1] = Byte(y)
		rows[2] = rows[0]
		rows[3] = rows[1]
		If Not bus.Write($02, $2b00, Varptr rows[0], 4, False) Or ..
				Not bus.Read($0b, $2e00, Varptr data[0], 720, 8) Then Return -1
		For Local x:Int = 0 Until 360
			Local actual:UInt = (UInt(data[x * 2]) Shl 8) | UInt(data[x * 2 + 1])
			If actual <> NextWord(state) Then errors :+ 1
		Next
	Next
	Return errors
End Function
