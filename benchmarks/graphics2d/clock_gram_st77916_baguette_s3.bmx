SuperStrict
Framework BRL.StandardIO
Import Embedded.Hardware.QSPI
Import "baguette_gram_pattern.bmx"
Import Embedded.Runtime.Memory

Function OpenBus:TQSPIBus(hz:Int)
	Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, UInt(hz), 25920)
	If Not bus Then RuntimeError "QSPI open"
	Return bus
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
