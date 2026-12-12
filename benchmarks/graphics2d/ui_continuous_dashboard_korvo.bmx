' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import Embedded.UI.Partial
Import "korvo_vsync_count.c"
Import "korvo_frame_wait.c"

Extern "C"
	Function RefreshCount:UInt() = "korvo_vsync_count"
	Function FrameWaitUs:UInt() = "korvo_frame_wait_us"
	Function PreserveUs:UInt() = "korvo_preserve_us"
End Extern

Const Samples:Int = 240
Const Direct:Int = 0, Replay:Int = 1, Timed:Int = 2, Live:Int = 3

Function Sweep(panel:TESP32RGBDisplay, mode:Int, hashes:UInt[], collectEvery:Int = 0)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local bench:TUIFrameBenchmark
	Local strings:UInt, arrays:UInt, collections:UInt, automatic:UInt
	Local storage:Byte Ptr
	If mode = Direct Then
		target.back.SetArcCacheBudget(4096)
		bench = TUIFrameBenchmark.Create(target,target.back)
	Else
		Local bytes:Int = 24 * target.back.Stride()
		storage = AllocateStrip(bytes)
		If Not storage Or IsPSRAM(storage) Then RuntimeError "SRAM workspace unavailable"
		Local ui:TUIContext = TPartialUIContext.CreateWithWorkspace(target,storage,bytes,TUIFrameBenchmark.CreateTheme())
		If Not ui Then RuntimeError "Adaptive renderer unavailable"
		Local wx:Int, wy:Int
		ui.Graphics().RenderTarget().RasterWindow(wx,wy).SetArcCacheBudget(4096)
		bench = TUIFrameBenchmark.CreateWithContext(target,target.back,ui)
	End If
	If Not bench Then RuntimeError "Dashboard setup failed"
	bench.loadGauge.SetTickCacheBudget(176)
	Local x:Int[UIInvalidRegionMaximum], y:Int[UIInvalidRegionMaximum]
	Local w:Int[UIInvalidRegionMaximum], h:Int[UIInvalidRegionMaximum]
	Local intervals:UInt[Samples], elapsed:UInt[Samples], compute:UInt[Samples], waits:UInt[Samples], preserve:UInt[Samples]
	For Local c:Int = 0 To 1
		bench.ConfigureCase(c)
		If mode <> Direct And panel.Present(target.back) <= 0 Then RuntimeError "Setup swap failed"
		Local count:Int = Samples
		If c = 0 Then count = UIFrameBenchmarkSamples
		Local previous:ULong
		Local refresh:UInt
		CollectObjects()
		Local sample:Int = -UIFrameBenchmarkWarmups
		While sample < count
			If sample = 0 And c = 1 And mode = Timed Then
				strings = StringAllocationCount()
				arrays = ArrayAllocationCount()
				collections = CollectionCount()
				automatic = AutomaticCollectionCount()
			End If
			If collectEvery > 0 And sample >= 0 And (sample + 1) Mod collectEvery = 0 Then CollectObjects()
			bench.ApplyCase(c)
			If mode = Direct Then
				If bench.ui.Present() <= 0 Then RuntimeError "Direct present failed"
			Else
				If bench.ui.layoutPending Then bench.ui.Layout()
				Local n:Int = bench.ui.invalidCount
				If n <= 0 Then RuntimeError "Missing damage"
				For Local i:Int = 0 Until n
					x[i] = bench.ui.invalidX0[i]
					y[i] = bench.ui.invalidY0[i]
					w[i] = bench.ui.invalidX1[i]-x[i]
					h[i] = bench.ui.invalidY1[i]-y[i]
				Next
				If bench.ui.Present() <= 0 Then RuntimeError "Tile submission failed"
				Local submit:ULong = MonotonicMicroseconds()
				If panel.PresentRegions(target.back,x,y,w,h,n) <= 0 Then RuntimeError "Swap failed"
				Local done:ULong = MonotonicMicroseconds()
				Local now:UInt = RefreshCount()
				If mode = Timed And c = 1 And sample >= 0 Then
					intervals[sample] = now-refresh
					elapsed[sample] = UInt(done-previous)
					compute[sample] = UInt(submit-previous)
					waits[sample] = FrameWaitUs()
					preserve[sample] = PreserveUs()
				End If
				refresh = now
				previous = done
			End If
			If c = 1 And sample >= 0 And mode <> Live And (mode <> Timed Or sample = Samples-1) Then
				Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
				If mode = Direct Then
					hashes[sample] = hash
				ElseIf hash <> hashes[sample] Then
					RuntimeError "Framebuffer mismatch at tick " + sample
				End If
			End If
			sample :+ 1
			If mode = Live And c = 1 And sample = count Then
				sample = 0
				bench.tickIndex = bench.tickIndex Mod 80
			End If
		Wend
	Next
	If mode = Timed Then
		arrays = ArrayAllocationCount()-arrays
		strings = StringAllocationCount()-strings
		collections = CollectionCount()-collections
		automatic = AutomaticCollectionCount()-automatic
		Print "MEMORY,collect_every=" + collectEvery + ",strings=" + strings + ",arrays=" + arrays + ",collections=" + collections + ",automatic=" + automatic
		For Local i:Int = 0 Until Samples
			Print "CADENCE,collect_every=" + collectEvery + ",tick=" + i + ",refreshes=" + intervals[i] + ",elapsed_us=" + elapsed[i] + ..
				",submit_us=" + compute[i] + ",wait_us=" + waits[i] + ",preserve_us=" + preserve[i]
		Next
	ElseIf mode = Replay Then
		For Local i:Int = 0 Until Samples
			Print "MATCH,tick=" + i + ",hash=" + hashes[i]
		Next
	End If
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[Samples]
Sweep(panel,Direct,hashes)
CollectObjects()
Sweep(panel,Timed,hashes)
CollectObjects()
Sweep(panel,Timed,hashes,16)
CollectObjects()
Sweep(panel,Replay,hashes)
Print "DASHBOARD,verified"
CollectObjects()
Sweep(panel,Live,hashes)
