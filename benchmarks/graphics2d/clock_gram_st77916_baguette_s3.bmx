SuperStrict
Framework BRL.StandardIO
Import Embedded.Hardware.QSPI
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Runtime.Memory

Function OpenBus:TQSPIBus(hz:Int)
	Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, UInt(hz), 25920)
	If Not bus Then RuntimeError "QSPI open"
	Return bus
End Function

Function NextWord:UInt(state:UInt Var)
	state :~ state Shl 13
	state :~ state Shr 17
	state :~ state Shl 5
	Return state & $ffff
End Function

Function WritePattern(panel:TST77916Display, state:UInt)
	Local strip:TDisplayBuffer = TDisplayBuffer.Create(360, 36, DisplayPixelFormatRGB565)
	If Not strip Then RuntimeError "Pattern strip allocation"
	For Local y:Int = 0 Until 360 Step 36
		Local dst:Short Ptr = Short Ptr(strip.Pixels())
		For Local i:Int = 0 Until 360 * 36
			dst[i] = Short(NextWord(state))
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

Function Trial(hz:Int, seed:UInt)
	Local bus:TQSPIBus = OpenBus(hz)
	Local config:TST77916Config = TST77916Config.HD18004C18()
	Local panel:TST77916Display = TST77916Display.Create(bus, config, 18)
	If Not panel Or Not panel.Initialize() Then RuntimeError "Panel init"
	config.initialization = Null
	CollectObjects()
	WritePattern(panel, seed)
	Local fast:Int = CheckPattern(bus, seed)
	bus.Close()
	Local slowBus:TQSPIBus = OpenBus(4000000)
	Local slow:Int = CheckPattern(slowBus, seed)
	slowBus.Close()
	Print "PATTERN,hz=" + hz + ",seed=" + seed + ",pixels=129600,fast_errors=" + fast + ",slow_errors=" + slow
End Function

Delay 3000
Local speeds:Int[] = [4000000, 8000000, 8888889, 10000000, 11428571, 13333333, 16000000, 20000000, 26666667, 40000000, 80000000]
For Local speed:Int = EachIn speeds
	For Local trialIndex:Int = 1 To 3
		CollectObjects()
		Trial(speed, UInt(trialIndex) * $13579b)
	Next
Next
Print "BAGUETTE,done"
