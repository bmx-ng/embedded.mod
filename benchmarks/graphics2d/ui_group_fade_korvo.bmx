' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_opacity_core.bmx"

Const TravelMs:Int = 1000
Const MaxSamples:Int = 512

Function Sweep(bench:TUIFrameBenchmark, group:TUIRotatedGroup, rows:Int, reverseEarly:Int, report:Int)
	Local endValue:Int = 73
	If reverseEarly Then endValue = 27
	' Capture the unobstructed scene at the exact gauge value used for dismissal.
	bench.loadGauge.SetValue(endValue)
	bench.ui.InvalidateAll()
	bench.ui.Present()
	Local reference:UInt = FrameHash(bench.frame.Pixels(),bench.frame.Size())
	group.SetOpacity(0)
	ShowGaugeDialog(bench,group)
	Local intervals:Int[MaxSamples], levels:Int[MaxSamples]
	Local count:Int, returning:Int, previousLevel:Int, peak:Int, turnMs:Int
	Local last:ULong = MonotonicMicroseconds()
	Local start:UInt = UInt(last / 1000)
	group.FadeTo(255,TravelMs,start)
	Repeat
		Local now:UInt = UInt(MonotonicMicroseconds()/1000)
		Local moving:Int = group.AdvanceFade(now)
		Local level:Int = group.Opacity()
		If Not returning Then
			If level < previousLevel Then RuntimeError "Rising fade changed direction"
			If (reverseEarly And now-start >= UInt(TravelMs/2)) Or Not moving Then
				peak = level
				turnMs = Int(now-start)
				group.FadeTo(0,TravelMs,now)
				If group.Opacity() <> peak Then RuntimeError "Opacity jumped on reversal"
				returning = True
			End If
		ElseIf level > previousLevel Then
			RuntimeError "Falling fade changed direction"
		End If
		previousLevel = level
		Local phase:Int = count Mod 160
		bench.loadGauge.SetValue(10 + Min(phase,160-phase))
		If returning And level = 0 Then bench.loadGauge.SetValue(endValue)
		Local target:TScanoutTarget = TScanoutTarget(bench.display)
		target.swaps = 0
		If Not bench.ui.Present() Then RuntimeError "Gauge presentation"
		If target.swaps <> 1 Then RuntimeError "Expected one gauge swap"
		Local done:ULong = MonotonicMicroseconds()
		If count >= MaxSamples Then RuntimeError "Cadence sample capacity"
		intervals[count] = Int(done-last)
		levels[count] = level
		last = done
		count :+ 1
	Until returning And previousLevel = 0
	If (reverseEarly And (peak <= 0 Or peak >= 255)) Or (Not reverseEarly And peak <> 255) Then RuntimeError "Fade endpoint"
	If Not bench.ui.DismissOverlay() Or Not bench.ui.Present() Then RuntimeError "Dialog dismissal"
	Local restored:UInt = FrameHash(bench.frame.Pixels(),bench.frame.Size())
	If restored <> reference Then RuntimeError "Dismissed framebuffer mismatch"
	If report Then
		For Local i:Int = 1 Until count
			Print "CADENCE," + rows + "," + reverseEarly + "," + i + "," + levels[i] + "," + intervals[i]
		Next
		Print "FADE,rows=" + rows + ",reverse=" + reverseEarly + ",samples=" + (count-1) + ",turn_ms=" + turnMs + ..
			",peak=" + peak + ",value=" + endValue + ",reference=" + reference + ",restored=" + restored
	End If
End Function

Function RunFade(panel:TESP32RGBDisplay, rows:Int, repeatDemo:Int, adaptive:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	Local storage:Byte Ptr
	Local arcBytes:Int
	If rows Then arcBytes = 4096
	Local bench:TUIFrameBenchmark = OpacityDashboard(panel,rows,target,storage,Null,arcBytes,adaptive)
	If rows Then bench.loadGauge.SetTickCacheBudget(176)
	Print "LAYOUT,rows=" + rows + ",adaptive=" + adaptive
	Local group:TUIRotatedGroup = GaugeDialog(0)
	Repeat
		For Local reverseEarly:Int = 0 To 1
			CollectObjects()
			Sweep(bench,group,rows,reverseEarly,Not repeatDemo)
			If repeatDemo Then Delay(350)
		Next
	Until Not repeatDemo
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
RunFade(panel,0,False)
RunFade(panel,24,False)
RunFade(panel,24,False,True)
Print "FADE,verified"
RunFade(panel,24,True,True)
