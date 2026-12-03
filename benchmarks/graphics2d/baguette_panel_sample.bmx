SuperStrict
Import Embedded.Hardware.QSPI

' Sample panel memory after timing. Include points on both sides of strip boundaries.
Function ReadPanelSample:Int(bus:TQSPIBus, hash:UInt Var)
	hash = $811c9dc5
	Local columns:Byte[4], rows:Byte[4], pixel:Byte[4]
	For Local y:Int = 0 Until 360
		If y Mod 36 > 1 And y Mod 36 < 34 And y Mod 7 Then Continue
		For Local x:Int = 11 Until 360 Step 23
			columns[0] = Byte(x Shr 8)
			columns[1] = Byte(x)
			columns[2] = columns[0]
			columns[3] = columns[1]
			rows[0] = Byte(y Shr 8)
			rows[1] = Byte(y)
			rows[2] = rows[0]
			rows[3] = rows[1]
			If Not bus.Write($02, $2a00, Varptr columns[0], 4, False) Or ..
					Not bus.Write($02, $2b00, Varptr rows[0], 4, False) Or ..
					Not bus.Read($0b, $2e00, Varptr pixel[0], 2, 8) Then Return False
			hash = (hash ~ UInt(pixel[0])) * 16777619
			hash = (hash ~ UInt(pixel[1])) * 16777619
		Next
	Next
	Return True
End Function
