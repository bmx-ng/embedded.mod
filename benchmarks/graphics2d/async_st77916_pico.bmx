SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"
Import "baguette_panel_sample.bmx"
Import "baguette_gram_pattern.bmx"

Function CheckBands(panel:TST77916Display, bus:TQSPIBus)
	Local strip:TDisplayBuffer = TDisplayBuffer.Create(360, 5, panel.PreferredPixelFormat())
	Local colors:UInt[] = [$ff0000, $00ff00, $0000ff, $ffffff]
	Local expected:Int[] = [$f800, $07e0, $001f, $ffff]
	For Local y:Int = 0 Until 360 Step 5
		strip.Clear(colors[y / 90])
		If panel.PresentLocalRegion(strip, 0, y) <= 0 Then RuntimeError "Band write"
	Next
	Local columns:Byte[] = [Byte(0), Byte(180), Byte(0), Byte(180)]
	Local rows:Byte[4], pixel:Byte[2]
	For Local band:Int = 0 Until 4
		Local y:Int = 45 + band * 90
		rows[0] = Byte(y Shr 8)
		rows[1] = Byte(y)
		rows[2] = rows[0]
		rows[3] = rows[1]
		If Not bus.Write($02, $2a00, Varptr columns[0], 4, False) Or ..
				Not bus.Write($02, $2b00, Varptr rows[0], 4, False) Or ..
				Not panel.ReadRegister($2e, Varptr pixel[0], 2) Then RuntimeError "Band read"
		If (Int(pixel[0]) Shl 8 | Int(pixel[1])) <> expected[band] Then RuntimeError "Band mismatch " + band
	Next
	Print "BANDS,verified"
End Function

Function RunCase(writeHz:UInt, capacity:Int, direct:Int = False)
	CollectObjects()
	Print "CASE,write_hz=" + writeHz + ",read_hz=4000000,capacity=" + capacity + ",direct=" + direct
	Local config:TST77916Config = TST77916Config.HD18004C18()
	Local bus:TQSPIBus = QSPIOpen(0, 14, 16, 17, 18, 19, 15, writeHz, capacity, 4000000)
	If Not bus Then RuntimeError "QSPI open failed"
	Local panel:TST77916Display = TST77916Display.Create(bus, config, 20, direct)
	If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
	Local format:Byte
	If Not panel.ReadRegister($0c, Varptr format, 1) Or format <> $55 Then RuntimeError "Unexpected pixel format " + Int(format)
	CheckBands(panel, bus)
	WritePattern(panel, $13579b)
	Local errors:Int = CheckPattern(bus, $13579b)
	Print "PATTERN,pixels=129600,errors=" + errors
	If errors Then RuntimeError "Pattern readback"
	Local expected:UInt[] = [UInt(1378291903), UInt(1688846005), UInt(1688846005)]
	For Local buffers:Int = 1 To 2
		For Local workload:Int = 0 Until 3
			CollectObjects()
			If workload = 0 Then
				Measure(panel, 10, buffers)
			Else
				MeasureUI(panel, 10, workload = 2, Null, buffers)
			End If
			Local hash:UInt
			If Not ReadPanelSample(bus, hash) Then RuntimeError "Panel sampling failed"
			Print "GRAM,buffers=" + buffers + ",workload=" + workload + ",hash=" + hash
			If hash <> expected[workload] Then RuntimeError "Panel sample mismatch"
		Next
	Next
	bus.Close()
End Function

Delay 5000
RunCase(4000000, 4092)
RunCase(4000000, 25920)
RunCase(16000000, 25920)
RunCase(40000000, 25920)
' Reverse the mode order in the second 40 MHz comparison.
RunCase(40000000, 25920, True)
RunCase(40000000, 25920, True)
RunCase(40000000, 25920)
Print "PICO,done"
