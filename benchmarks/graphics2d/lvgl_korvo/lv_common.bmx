' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Import BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import "lv_sources.bmx"
Import "dashboard.c"

Extern "C"
	Function SetHardwareFills(enabled:Int) = "korvo_set_hw_fills"
	Function CompletedFills:Int() = "korvo_completed_fills"
	Function ProfileInstalled:Int() = "korvo_profile_installed"
	Function EnableProbes(enabled:Int) = "korvo_enable_probes"
	Function DumpFrame(p:Byte Ptr, mode:Int) = "korvo_dump_frame"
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

Function LVRun(panel:TESP32RGBDisplay, bounds:Int[], verify:Int, hashes:UInt[], traceDamage:Int = False, capture:Int = False)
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
			If capture And c = 2 And sample = 6 Then DumpFrame(frame.Pixels(),2)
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
