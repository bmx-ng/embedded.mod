' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_opacity_core.bmx"

Const Samples:Int = 5

Function Measure(panel:TESP32RGBDisplay, alpha:Int, rows:Int, hashes:UInt[], restored:UInt Var, demo:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	Local storage:Byte Ptr
	Local bench:TUIFrameBenchmark = OpacityDashboard(panel,rows,target,storage)
	Local groupBytes:Int
	If alpha >= 0 Then
		Local group:TUIRotatedGroup = GaugeDialog(alpha)
		groupBytes = group.RasterBytes()
		ShowGaugeDialog(bench,group)
	End If
	If demo Then
		Print "OPACITY,demo"
		While True
			Delay(250)
			bench.ApplyCase(3)
			If Not bench.ui.Present() Then RuntimeError "Demo presentation"
		Wend
	End If
	For Local sample:Int = -2 Until Samples
		CollectObjects()
		target.swaps = 0
		If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
		Local prep:ULong, render:ULong, present:ULong, regions:Int, pixels:Long
		Local start:ULong = MonotonicMicroseconds()
		bench.ExecuteFrame(3, prep, render, present, regions, pixels)
		Local elapsed:ULong = MonotonicMicroseconds() - start
		If target.swaps <> 1 Then RuntimeError "Unexpected swap count"
		If sample < 0 Then Continue
		Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
		If rows Or alpha = 0 Then
			If hash <> hashes[sample] Then RuntimeError "Opacity frame mismatch"
		Else
			hashes[sample] = hash
		End If
		Print "OPACITY,alpha=" + alpha + ",rows=" + rows + ",sample=" + sample + ",group_bytes=" + groupBytes + ..
			",strip_bytes=" + rows*target.back.Stride() + ",pixels=" + pixels + ",render_us=" + render + ..
			",total_us=" + elapsed + ",hash=" + hash
	Next
	If alpha >= 0 Then
		bench.ui.DismissOverlay()
		If Not bench.ui.Present() Then RuntimeError "Dismissal presentation"
	End If
	Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
	If alpha < 0 And rows = 0 Then restored = hash
	If hash <> restored Then RuntimeError "Dismissed dashboard mismatch"
	Print "RESTORE,alpha=" + alpha + ",rows=" + rows + ",hash=" + hash
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[Samples]
Local restored:UInt
For Local level:Int = -1 To 4
	Local alpha:Int = Max(-1, Min(255, level * 64))
	For Local rows:Int = 0 To 24 Step 24
		Measure(panel,alpha,rows,hashes,restored)
		CollectObjects()
	Next
Next
Print "OPACITY,verified"
Measure(panel,128,0,hashes,restored,True)
