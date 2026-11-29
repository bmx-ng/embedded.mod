SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"
Import "baguette_panel_sample.bmx"

Function OpenPanelBus:TQSPIBus(clockHz:Int, staging:Int)
	Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, UInt(clockHz), staging)
	If Not bus Then RuntimeError "QSPI open failed"
	Return bus
End Function

Function RunWorkload(clockHz:Int, staging:Int, buffers:Int, workload:Int)
	Local bus:TQSPIBus = OpenPanelBus(clockHz, staging)
	Local config:TST77916Config = TST77916Config.HD18004C18()
	Local panel:TST77916Display = TST77916Display.Create(bus, config, 18)
	If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
	config.initialization = Null
	CollectObjects()
	Print "CASE,clock=" + clockHz + ",staging=" + staging + ",buffers=" + buffers + ",workload=" + workload
	If workload = 0 Then
		Measure(panel, 10, buffers)
	Else
		MeasureUI(panel, 10, workload = 2, Null, buffers)
	End If
	Local fastHash:UInt, slowHash:UInt
	Local fastRead:Int = ReadPanelSample(bus, fastHash)
	bus.Close()
	' Re-open the host peripheral without resetting or writing pixels to the panel.
	Local slowBus:TQSPIBus = OpenPanelBus(4000000, 4092)
	Local slowRead:Int = ReadPanelSample(slowBus, slowHash)
	slowBus.Close()
	Print "GRAM,fast_ok=" + fastRead + ",fast_hash=" + fastHash + ",slow_ok=" + slowRead + ",slow_hash=" + slowHash
End Function

Delay 3000
Local speeds:Int[] = [4000000, 8000000, 8888889, 10000000, 11428571, 13333333, 16000000, 20000000, 26666667, 40000000, 80000000]
Local capacities:Int[] = [4092, 25920]
For Local speed:Int = EachIn speeds
	For Local staging:Int = EachIn capacities
		For Local buffers:Int = 1 To 2
			For Local workload:Int = 0 Until 3
				Delay 20
				CollectObjects()
				RunWorkload(speed, staging, buffers, workload)
			Next
		Next
	Next
Next
Print "BAGUETTE,done"
