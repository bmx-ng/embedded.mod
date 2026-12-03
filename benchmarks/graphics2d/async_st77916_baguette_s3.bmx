SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"

Import "baguette_panel_sample.bmx"

Function CheckQueue(panel:TST77916Display, bus:TQSPIBus)
	Local payload:Byte[] = [Byte($f8), Byte(0)]
	Local position:Byte[] = [Byte(0), Byte(180), Byte(0), Byte(180)]
	If Not bus.Write($02, $2a00, Varptr position[0], 4, False) Or ..
			Not bus.Write($02, $2b00, Varptr position[0], 4, False) Then RuntimeError "Test pixel window"
	If Not bus.BeginQuadWrite($32, $2c00, payload, 2) Then RuntimeError "Queue test pixel"
	If bus.BeginQuadWrite($32, $2c00, payload, 2) Or bus.Write($02, $2c00, Null, 0, False) Or ..
			panel.ReadRegister($0c, Varptr position[0], 1) Then RuntimeError "Pending write accepted a conflicting operation"
	CollectObjects()
	If Not bus.FinishWrite() Or bus.FinishWrite() Then RuntimeError "Completion state"
	Local pixel:Byte[4]
	If Not panel.ReadRegister($2e, Varptr pixel[0], 2) Or pixel[0] <> $f8 Or pixel[1] <> 0 Then RuntimeError "Queued red pixel readback"
	If Not bus.BeginQuadWrite($32, $2c00, payload, 2) Then RuntimeError "Queue before close"
	bus.Close()
	If bus.SupportsQueuedQuad() Or bus.FinishWrite() Then RuntimeError "Closed bus still active"
End Function

Function RunCase(staging:Int, buffers:Int, reference:UInt[], baseline:Int)
	Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, 4000000, staging)
	If Not bus Then RuntimeError "QSPI open failed"
	Local config:TST77916Config = TST77916Config.HD18004C18()
	Local panel:TST77916Display = TST77916Display.Create(bus, config, 18)
	If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
	config.initialization = Null
	Print "CASE,clock=4000000,staging=" + staging + ",buffers=" + buffers
	For Local workload:Int = 0 Until 3
		Delay 20
		CollectObjects()
		If workload = 0 Then
			Measure(panel, 10, buffers)
		Else
			MeasureUI(panel, 10, workload = 2, Null, buffers)
		End If
		Local hash:UInt
		If Not ReadPanelSample(bus, hash) Then RuntimeError "Panel sampling failed"
		Print "GRAM,workload=" + workload + ",hash=" + hash
		If baseline Then
			reference[workload] = hash
		Else If hash <> reference[workload] Then
			RuntimeError "Panel sample mismatch"
		End If
	Next
	CheckQueue(panel, bus)
End Function

Delay 3000
Local reference:UInt[] = New UInt[3]
Local capacities:Int[] = [4092, 25920]
For Local staging:Int = EachIn capacities
	For Local buffers:Int = 1 To 2
		CollectObjects()
		RunCase(staging, buffers, reference, staging = 4092 And buffers = 1)
	Next
Next
Print "BAGUETTE,done"
