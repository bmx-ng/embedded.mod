' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import Embedded.UI.Partial

Import "korvo_frame_wait.c"
Extern "C"
	Function FrameWaitUs:UInt() = "korvo_frame_wait_us"
	Function PreserveUs:UInt() = "korvo_preserve_us"
End Extern

Type TDashboardPaintProbe Extends TPartialUIContext
	Field treeUs:ULong, gaugeUs:ULong, chartUs:ULong
	Method DrawScene(context:TEmbedded2DContext, x:Int, y:Int, w:Int, h:Int) Override
		Local start:ULong = MonotonicMicroseconds()
		Super.DrawScene(context,x,y,w,h)
		treeUs :+ MonotonicMicroseconds()-start
	End Method
	Method _DrawWidget(widget:TUIWidget, x:Int, y:Int, w:Int, h:Int) Override
		If TUIArcGauge(widget) Then
			Local start:ULong = MonotonicMicroseconds()
			Super._DrawWidget(widget,x,y,w,h)
			gaugeUs :+ MonotonicMicroseconds()-start
		ElseIf TUISparkline(widget) Then
			Local start:ULong = MonotonicMicroseconds()
			Super._DrawWidget(widget,x,y,w,h)
			chartUs :+ MonotonicMicroseconds()-start
		Else
			Super._DrawWidget(widget,x,y,w,h)
		End If
	End Method
End Type

Const Rows:Int = 24

Function Measure(panel:TESP32RGBDisplay, adaptive:Int, hashes:UInt[], fixedPixels:Int[], profile:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local bytes:Int = Rows * target.back.Stride()
	Local storage:Byte Ptr = AllocateStrip(bytes)
	If Not storage Or IsPSRAM(storage) Then RuntimeError "Internal workspace allocation failed"
	Local theme:TUITheme = TUIFrameBenchmark.CreateTheme()
	Local ui:TUIContext
	Local probe:TDashboardPaintProbe
	If profile Then
		probe = New TDashboardPaintProbe
		probe.InitializePartial(TPartial2DRenderer.CreateWithWorkspace(target,storage,bytes),theme)
		ui = probe
	ElseIf adaptive Then
		ui = TPartialUIContext.CreateWithWorkspace(target,storage,bytes,theme)
	Else
		Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(),Rows,target.PreferredPixelFormat(),storage)
		ui = TPartialUIContext.CreateWithRenderer(TPartial2DRenderer.CreateWithBuffer(target,buffer),theme)
	End If
	If Not ui Then RuntimeError "Partial UI initialization failed"
	Local wx:Int, wy:Int
	ui.Graphics().RenderTarget().RasterWindow(wx,wy).SetArcCacheBudget(4096)
	Local bench:TUIFrameBenchmark = TUIFrameBenchmark.CreateWithContext(target,target.back,ui)
	If Not bench Then RuntimeError "Dashboard setup failed"
	bench.loadGauge.SetTickCacheBudget(176)
	Local x:Int[UIInvalidRegionMaximum], y:Int[UIInvalidRegionMaximum]
	Local w:Int[UIInvalidRegionMaximum], h:Int[UIInvalidRegionMaximum]
	For Local c:Int = 0 To 2
		bench.ConfigureCase(c)
		' Initial scene and case setup have already copied into the back buffer.
		If panel.Present(target.back) <= 0 Then RuntimeError "Setup swap failed"
		For Local sample:Int = -UIFrameBenchmarkWarmups Until UIFrameBenchmarkSamples
			CollectObjects()
			target.copies = 0
			target.copiedBytes = 0
			target.copyUs = 0
			If probe Then
				probe.treeUs = 0
				probe.chartUs = 0
				probe.gaugeUs = 0
			End If
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local start:ULong = MonotonicMicroseconds()
			bench.ApplyCase(c)
			If ui.layoutPending Then ui.Layout()
			Local n:Int = ui.invalidCount
			If Not n Then RuntimeError "Missing dashboard damage"
			For Local i:Int = 0 Until n
				x[i] = ui.invalidX0[i]
				y[i] = ui.invalidY0[i]
				w[i] = ui.invalidX1[i]-x[i]
				h[i] = ui.invalidY1[i]-y[i]
			Next
			Local prepared:ULong = MonotonicMicroseconds()
			If ui.Present() <= 0 Then RuntimeError "Partial UI submission failed"
			Local rendered:ULong = MonotonicMicroseconds()
			If panel.PresentRegions(target.back,x,y,w,h,n) <= 0 Then RuntimeError "Frame swap failed"
			Local done:ULong = MonotonicMicroseconds()
			If sample < 0 Or c = 0 Then Continue
			Local slot:Int = c * UIFrameBenchmarkSamples + sample
			Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
			If hash <> hashes[slot] Then RuntimeError "Direct framebuffer mismatch"
			Local pixels:Int = target.copiedBytes / 2
			If adaptive And pixels <> fixedPixels[slot] Then RuntimeError "Damage mismatch"
			fixedPixels[slot] = pixels
			If probe Then
				Print "PHASE,case=" + bench.CaseName(c) + ",sample=" + sample + ",widgets_us=" + probe.treeUs + ..
					",gauge_us=" + probe.gaugeUs + ",chart_us=" + probe.chartUs + ",copy_us=" + target.copyUs + ..
					",prepare_us=" + (prepared-start) + ",preserve_us=" + PreserveUs() + ",wait_us=" + FrameWaitUs() + ..
					",submit_us=" + (rendered-start) + ",total_us=" + (done-start) + ",hash=" + hash
				Continue
			End If
			Print "TILE,adaptive=" + adaptive + ",case=" + bench.CaseName(c) + ",sample=" + sample + ..
				",bytes=" + bytes + ",pixels=" + pixels + ",tiles=" + target.copies + ..
				",render_copy_us=" + (rendered-prepared) + ",submit_us=" + (rendered-start) + ",wait_us=" + FrameWaitUs() + ",preserve_us=" + PreserveUs() + ..
				",total_us=" + (done-start) + ",hash=" + hash
		Next
	Next
	FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[UIFrameBenchmarkCaseCount * UIFrameBenchmarkSamples]
Local damage:Long[] = New Long[hashes.Length]
Local pixels:Int[] = New Int[hashes.Length]
If Not panel.WaitVSync() Then RuntimeError "VSYNC measurement"
Local first:ULong = MonotonicMicroseconds()
For Local i:Int = 0 Until 16
	If Not panel.WaitVSync() Then RuntimeError "VSYNC measurement"
Next
Print "PERIOD,us=" + ((MonotonicMicroseconds()-first)/16)
Run(panel,0,0,hashes,damage,Null,True,4096)
CollectObjects()
Measure(panel,False,hashes,pixels)
CollectObjects()
Measure(panel,True,hashes,pixels)
CollectObjects()
Measure(panel,True,hashes,pixels,True)
Print "DASHBOARD,verified"
While True
	Delay(1000)
Wend
