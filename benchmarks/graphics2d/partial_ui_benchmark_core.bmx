SuperStrict
Import BRL.StandardIO
Import "partial_benchmark_core.bmx"
Import Embedded.UI.Partial
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8

Function MeasureUI(panel:TDisplay, divisor:Int, dirty:Int, drawBuffer:TDisplayBuffer = Null, buffers:Int = 1)
	Local display:TMeasuredDisplay = New TMeasuredDisplay
	display.panel = panel
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local ui:TUIContext
	If divisor = 1 Then
		If drawBuffer Then
			ui = TUIContext.CreateWithBuffer(drawBuffer, display, theme)
		Else
			ui = TUIContext.Create(display, theme)
		End If
	Else
		If drawBuffer Then
			ui = TPartialUIContext.CreateWithRenderer(TPartial2DRenderer.CreateWithBuffer(display, drawBuffer), theme)
		Else
			ui = TPartialUIContext.CreatePartial(display, display.Height() / divisor, theme, buffers)
		End If
	End If
	If Not ui Then RuntimeError "UI creation failed"
	ui.Root().SetPadding(12)
	ui.Root().Label("Baguette S3 / ST77916")
	Local progress:TUIProgressBar = ui.Root().ProgressBar(0, 100, 0)
	progress.SetHeight(24)
	If ui.Present() <= 0 Then RuntimeError "Initial UI presentation failed"
	display.submissions = 0
	display.submitTime = 0
	display.waitTime = 0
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
		",buffers=" + buffers + ",wait_us=" + display.waitTime + ",submit_us=" + display.submitTime + ",payload_bytes=" + display.pixels * 2 + ..
		",submissions=" + display.submissions + ",arena_allocations=" + delta
	ui.Close()
End Function

