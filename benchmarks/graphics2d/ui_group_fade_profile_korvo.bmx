' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_opacity_core.bmx"
Import "korvo_frame_wait.c"

Extern "C"
	Function FrameWaitUs:UInt() = "korvo_frame_wait_us"
End Extern

Const Samples:Int = 32
Type TFadeProbe Extends TScanoutStripUI
	Field gauge:TUIWidget, dialog:TUIWidget
	Field gaugeUs:ULong, dialogUs:ULong
	Method _DrawWidget(widget:TUIWidget, x:Int, y:Int, w:Int, h:Int) Override
		If widget <> gauge And widget <> dialog Then
			Super._DrawWidget(widget,x,y,w,h)
			Return
		End If
		Local start:ULong = MonotonicMicroseconds()
		Super._DrawWidget(widget,x,y,w,h)
		Local elapsed:ULong = MonotonicMicroseconds()-start
		If widget = gauge Then gaugeUs :+ elapsed Else dialogUs :+ elapsed
	End Method
End Type

Function Profile(panel:TESP32RGBDisplay, rows:Int, hashes:UInt[], restored:UInt Var, arcBytes:Int, tickBytes:Int, adaptive:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	Local ui:TFadeProbe = New TFadeProbe
	Local storage:Byte Ptr
	Local bench:TUIFrameBenchmark = OpacityDashboard(panel,rows,target,storage,ui,arcBytes,adaptive)
	bench.loadGauge.SetTickCacheBudget(tickBytes)
	Print "CACHE,arc=" + arcBytes + ",ticks=" + tickBytes + ",adaptive=" + adaptive
	Local group:TUIRotatedGroup = GaugeDialog(0)
	ui.gauge = bench.loadGauge
	ui.dialog = group
	ShowGaugeDialog(bench,group)
	Local report:ULong[Samples*8]
	For Local pass:Int = 0 To 1
		CollectObjects()
		For Local frame:Int = -3 Until Samples
			Local i:Int = frame+3
			Local alpha:Int = Min(i Mod 32,32-(i Mod 32))*15
			target.copyUs = 0
			target.copies = 0
			target.swaps = 0
			ui.gaugeUs = 0
			ui.dialogUs = 0
			Local start:ULong = MonotonicMicroseconds()
			group.SetOpacity(alpha)
			bench.loadGauge.SetValue(10+i)
			ui.Render()
			Local rendered:ULong = MonotonicMicroseconds()
			If ui.Graphics().PresentDirty(target) <= 0 Or target.swaps <> 1 Then RuntimeError "Fade swap failed"
			Local done:ULong = MonotonicMicroseconds()
			If frame < 0 Then Continue
			If pass Then
				Local hash:UInt = FrameHash(bench.frame.Pixels(),bench.frame.Size())
				If rows And hash <> hashes[frame] Then RuntimeError "Fade hash mismatch"
				hashes[frame] = hash
				Print "PIXELS," + rows + "," + frame + "," + alpha + "," + hash
			Else
				Local j:Int = frame*8
				report[j] = ui.gaugeUs
				report[j+1] = ui.dialogUs
				report[j+2] = target.copyUs
				report[j+3] = FrameWaitUs()
				report[j+4] = rendered-start
				report[j+5] = done-rendered
				report[j+6] = done-start
				report[j+7] = target.copies
			End If
		Next
	Next
	For Local i:Int = 0 Until Samples
		Local line:String = "PHASE," + rows + "," + i
		For Local k:Int = 0 Until 8
			line :+ "," + report[i*8+k]
		Next
		Print line
	Next
	If Not ui.DismissOverlay() Or Not ui.Present() Then RuntimeError "Dismissal failed"
	Local hash:UInt = FrameHash(bench.frame.Pixels(),bench.frame.Size())
	ui.InvalidateAll()
	ui.Present()
	If FrameHash(bench.frame.Pixels(),bench.frame.Size()) <> hash Or (rows And hash <> restored) Then RuntimeError "Dismissed hash mismatch"
	restored = hash
	Print "RESTORE," + rows + "," + hash
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[Samples]
Local restored:UInt
Profile(panel,0,hashes,restored,0,0)
CollectObjects()
Profile(panel,24,hashes,restored,0,0)
CollectObjects()
Profile(panel,24,hashes,restored,4096,0)
CollectObjects()
Profile(panel,24,hashes,restored,4096,176)
CollectObjects()
Profile(panel,24,hashes,restored,4096,176,True)
Print "PROFILE,verified"
While True
	Delay(1000)
Wend
