SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"
Import "baguette_panel_sample.bmx"
Import "baguette_gram_pattern.bmx"

Function Run(maxTransfer:Int, direct:Int = False, writeHz:UInt = 40000000)
	Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, writeHz, maxTransfer, 4000000)
	If Not bus Then RuntimeError "QSPI open failed"
	Local config:TST77916Config = TST77916Config.HD18004C18()
	Local panel:TST77916Display = TST77916Display.Create(bus, config, 18, direct)
	If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
	config.initialization = Null
	Print "BUS,write_hz=" + writeHz + ",read_hz=4000000,max_transfer=" + maxTransfer + ",direct=" + direct
	For Local i:Int = 1 To 3
		CollectObjects()
		Local seed:UInt = UInt(i) * $13579b
		WritePattern(panel, seed)
		Local errors:Int = CheckPattern(bus, seed)
		Print "PATTERN,seed=" + seed + ",pixels=129600,errors=" + errors
		If errors <> 0 Then RuntimeError "Pattern readback failed"
	Next
	For Local buffers:Int = 1 To 2
		For Local workload:Int = 0 Until 3
			Delay 20
			CollectObjects()
			Local expected:UInt = 1688846005
			If workload = 0 Then
				Measure(panel, 10, buffers)
				expected = 1378291903
			Else
				MeasureUI(panel, 10, workload = 2, Null, buffers)
			End If
			Local hash:UInt
			If Not ReadPanelSample(bus, hash) Or hash <> expected Then RuntimeError "Workload readback failed"
			Print "GRAM,workload=" + workload + ",hash=" + hash
		Next
	Next
	bus.Close()
End Function

Delay 3000
Run(4092)
CollectObjects()
Run(25920)
CollectObjects()
Run(4092, True)
CollectObjects()
Run(25920, True)
CollectObjects()
Run(4092, True, 80000000)
CollectObjects()
Run(25920, True, 80000000)
Print "BAGUETTE,done"
