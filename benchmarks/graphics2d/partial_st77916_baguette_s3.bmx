SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"
Import "baguette_static_frame.c"
Extern "C"
	Function StaticFrame:Byte Ptr() = "baguette_benchmark_frame"
End Extern

Delay 3000
Print "BAGUETTE,start,clock=4000000,arena=" + ArenaCapacity()
Local config:TST77916Config = TST77916Config.HD18004C18()
Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, 4000000)
If Not bus Then RuntimeError "QSPI open failed"
Local panel:TST77916Display = TST77916Display.Create(bus, config, 18)
If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
config.initialization = Null
CollectObjects()
For Local i:Int = 1 Until 5
	Local divisor:Int = 1
	Select i
		Case 1
			divisor = 2
		Case 2
			divisor = 4
		Case 3
			divisor = 10
		Case 4
			divisor = 20
	End Select
	Local raster:TDisplayBuffer = TDisplayBuffer.CreateExternal(360, 360 / divisor, DisplayPixelFormatRGB565, StaticFrame())
	If Not raster Then RuntimeError "Static raster unavailable"
	Print "BUFFER,storage=static_sram,draw_bytes=" + raster.Size()
	Measure(panel, divisor, 1, raster)
	CollectObjects()
	Delay 20
	MeasureUI(panel, divisor, False, raster)
	CollectObjects()
	Delay 20
	MeasureUI(panel, divisor, True, raster)
	CollectObjects()
	Delay 20
Next
Print "BAGUETTE,done"
bus.Close()
