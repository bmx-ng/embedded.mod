SuperStrict
Framework BRL.StandardIO
Import "partial_benchmark_core.bmx"
Import Embedded.UI.Partial
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8

Function MeasureUI(panel:TDisplay, divisor:Int, dirty:Int)
	Local display:TMeasuredDisplay = New TMeasuredDisplay
	display.panel = panel
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local ui:TUIContext
	If divisor = 1 Then
		ui = TUIContext.Create(display, theme)
	Else
		ui = TPartialUIContext.CreatePartial(display, display.Height() / divisor, theme)
	End If
	If Not ui Then RuntimeError "UI creation failed"
	ui.Root().SetPadding(12)
	ui.Root().Label("Baguette S3 / ST77916")
	Local progress:TUIProgressBar = ui.Root().ProgressBar(0, 100, 0)
	progress.SetHeight(24)
	If ui.Present() <= 0 Then RuntimeError "Initial UI presentation failed"
	display.submissions = 0
	display.submitTime = 0
	display.pixels = 0
	Local allocations:UInt = ArenaAllocationCount()
	Local start:ULong = MonotonicMicroseconds()
	For Local i:Int = 1 To 12
		progress.SetValue(i * 8)
		If Not dirty Then ui.InvalidateAll()
		If ui.Present() <= 0 Then RuntimeError "UI presentation failed"
	Next
	Local elapsed:ULong = MonotonicMicroseconds() - start
	Local delta:UInt = ArenaAllocationCount() - allocations
	Print "UI,frames=12,dirty=" + dirty + ",divisor=" + divisor + ",total_us=" + elapsed + ..
		",submit_us=" + display.submitTime + ",payload_bytes=" + display.pixels * 2 + ..
		",submissions=" + display.submissions + ",arena_allocations=" + delta
	ui.Close()
End Function

Delay 3000
Print "BAGUETTE,start,clock=4000000,arena=" + ArenaCapacity()
Local config:TST77916Config = TST77916Config.HD18004C18()
Local bus:TQSPIBus = QSPIOpen(0, 12, 13, 14, 16, 17, 15, 4000000)
If Not bus Then RuntimeError "QSPI open failed"
Local panel:TST77916Display = TST77916Display.Create(bus, config, 18)
If Not panel Or Not panel.Initialize() Then RuntimeError "Panel initialization failed"
For Local divisor:Int = EachIn [20, 10, 4, 2, 1]
	CollectObjects()
	Local drawBytes:Int = DisplayMinimumStride(panel.Width(), panel.PreferredPixelFormat()) * (panel.Height() / divisor)
	If UInt(drawBytes) > ArenaCapacity() Then
		Print "SKIP,divisor=" + divisor + ",draw_bytes=" + drawBytes + ",arena_bytes=" + ArenaCapacity()
		Continue
	End If
	Print "BEGIN,divisor=" + divisor
	Measure(panel, divisor, 1)
	CollectObjects()
	MeasureUI(panel, divisor, False)
	CollectObjects()
	MeasureUI(panel, divisor, True)
Next
Print "BAGUETTE,done"
bus.Close()
