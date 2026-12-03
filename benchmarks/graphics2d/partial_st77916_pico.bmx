SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D.Partial
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI
Import Embedded.System.Time
Import Embedded.Runtime.Memory

Import "partial_benchmark_core.bmx"

Local config:TST77916Config = TST77916Config.HD18004C18()
Local bus:TQSPIBus = QSPIOpen(0, 14, 16, 17, 18, 19, 15, config.recommendedBusHz)
If Not bus Then RuntimeError "QSPI open failed"
Local display:TST77916Display = TST77916Display.Create(bus, config, 20)
If Not display Or Not display.Initialize() Then RuntimeError "ST77916 initialization failed"
For Local divisor:Int = EachIn [1, 2, 4, 10, 20]
	Measure(display, divisor, 1)
	CollectObjects()
	If divisor > 1 Then
		Measure(display, divisor, 2)
		CollectObjects()
	End If
Next
bus.Close()
