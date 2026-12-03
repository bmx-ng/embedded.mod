SuperStrict
Framework BRL.StandardIO
Import "partial_ui_benchmark_core.bmx"
Import "baguette_full_frame.c"
Extern "C"
	Function StaticFrame:Byte Ptr() = "baguette_benchmark_full_frame"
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
Local raster:TDisplayBuffer = TDisplayBuffer.CreateExternal(360, 360, DisplayPixelFormatRGB565, StaticFrame())
Print "FULL,draw_bytes=" + raster.Size() + ",free_block=" + HeapLargestFreeBlock()
Measure(panel, 1, 1, raster)
CollectObjects()
Delay 20
MeasureUI(panel, 1, False, raster)
CollectObjects()
Delay 20
MeasureUI(panel, 1, True, raster)
Print "BAGUETTE,done"
bus.Close()
