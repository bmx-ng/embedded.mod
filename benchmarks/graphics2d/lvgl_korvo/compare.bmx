' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import "lv_sources.bmx"
Import "dashboard.c"

Extern "C"
	Function SetHardwareFills(enabled:Int) = "korvo_set_hw_fills"
	Function CompletedFills:Int() = "korvo_completed_fills"
	Function ProfileInstalled:Int() = "korvo_profile_installed"
	Function EnableProbes(enabled:Int) = "korvo_enable_probes"
	Function LVSetup(pixels:Byte Ptr, bounds:Int Ptr) = "korvo_lv_setup"
	Function LVApply(c:Int, tick:Int) = "korvo_lv_apply"
	Function LVRender:Int(pixels:Byte Ptr, forceFull:Int, xs:Int Ptr, ys:Int Ptr, ws:Int Ptr, hs:Int Ptr) = "korvo_lv_render"
End Extern

Function RecordBounds(widget:TUIWidget, bounds:Int[], index:Int Var)
	If index * 4 + 3 >= bounds.Length Then RuntimeError "Dashboard layout changed"
	bounds[index*4] = widget.X()
	bounds[index*4+1] = widget.Y()
	bounds[index*4+2] = widget.Width()
	bounds[index*4+3] = widget.Height()
	index :+ 1
	For Local child:TUIWidget = EachIn widget.uiChildren
		RecordBounds(child, bounds, index)
	Next
End Function

Function LVRun(panel:TESP32RGBDisplay, bounds:Int[], verify:Int, hashes:UInt[], traceDamage:Int = False)
	Local frame:TDisplayBuffer = panel.CreateBuffer()
	Local names:String[] = ["single_status", "dashboard_tick", "full_redraw"]
	Local xs:Int[64], ys:Int[64], ws:Int[64], hs:Int[64]
	LVSetup(frame.Pixels(), Varptr bounds[0])
	Local n:Int = LVRender(frame.Pixels(), True, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0])
	If n <> 1 Or panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0], n) <= 0 Then RuntimeError "Initial LVGL refresh failed"
	Local tick:Int
	For Local c:Int = 0 To 2
		For Local sample:Int = -2 Until 7
			CollectObjects()
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local old:Byte Ptr = frame.Pixels()
			Local start:ULong = MonotonicMicroseconds()
			tick :+ 1
			LVApply(c, tick)
			Local renderStart:ULong = MonotonicMicroseconds()
			n = LVRender(old, verify, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0])
			Local rendered:ULong = MonotonicMicroseconds()
			If n <= 0 Then RuntimeError "Invalid LVGL flush batch"
			If (verify Or c = 2) And (n <> 1 Or ws[0] <> 800 Or hs[0] <> 480) Then RuntimeError "Expected full redraw"
			Local pixels:Int
			For Local i:Int = 0 Until n
				pixels :+ ws[i] * hs[i]
			Next
			If panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr ws[0], Varptr hs[0], n) <= 0 Then RuntimeError "LVGL swap failed"
			Local elapsed:ULong = MonotonicMicroseconds() - start
			If frame.Pixels() = old Or Not IsPSRAM(frame.Pixels()) Then RuntimeError "Back buffer did not alternate in PSRAM"
			If c = 0 Or sample < 0 Then Continue
			Local hash:UInt = FrameHash(frame.Pixels(), frame.Size())
			Local slot:Int = c * 7 + sample
			If verify Then
				If hash <> hashes[slot] Then RuntimeError "LVGL incremental versus full redraw mismatch"
			Else
				hashes[slot] = hash
				If traceDamage And c = 1 Then
					For Local i:Int = 0 Until n
						Print "LVRECT,sample=" + sample + ",x=" + xs[i] + ",y=" + ys[i] + ",w=" + ws[i] + ",h=" + hs[i]
					Next
				End If
				Print "LVGL,case=" + names[c] + ",sample=" + sample + ",regions=" + n + ",pixels=" + pixels + ..
					",render_us=" + (rendered-renderStart) + ",total_us=" + elapsed + ",swaps=1,hash=" + hash
			End If
		Next
	Next
End Function

Delay 3000
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Expected two scanout buffers"
Local hashes:UInt[] = New UInt[21], damage:Long[] = New Long[21]
If ProfileInstalled() Then
	SetHardwareFills(False)
	Local layout:TUIFrameBenchmark = TUIFrameBenchmark.Create(panel, panel.CreateBuffer())
	Local boxes:Int[] = New Int[18*4], boxCount:Int
	RecordBounds(layout.ui.Root(), boxes, boxCount)
	If boxCount <> 18 Then RuntimeError "Unexpected widget count"
	Local lvHashes:UInt[] = New UInt[21]
	For Local enabled:Int = 0 To 1
		EnableProbes(enabled)
		Print "PROBES,enabled=" + enabled
		Run(panel, 0, enabled, hashes, damage, Null, True, 4096)
		LVRun(panel, boxes, False, lvHashes)
		LVRun(panel, boxes, True, lvHashes)
		Print "LVGL,verified"
		CollectObjects()
	Next
Else
	For Local pass:Int = 0 To 1
		Local enabled:Int = pass = 0
		SetHardwareFills(enabled)
		Print "FILLS,enabled=" + enabled
		Run(panel, 0, pass, hashes, damage, Null, True, 4096)
		Print "FILLS,completed=" + CompletedFills()
		If enabled And CompletedFills() = 0 Then RuntimeError "PPA completed no fills"
		CollectObjects()
	Next
	Local scene:TUIFrameBenchmark = TUIFrameBenchmark.Create(panel, panel.CreateBuffer())
	Local bounds:Int[] = New Int[18*4], index:Int
	RecordBounds(scene.ui.Root(), bounds, index)
	If index <> 18 Then RuntimeError "Unexpected widget count"
	LVRun(panel, bounds, False, hashes, True)
	LVRun(panel, bounds, True, hashes)
	Print "LVGL,verified"
End If
Print "KORVO,done"
While True
	Delay 1000
Wend
