' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"

Const Samples:Int = 5

Type TDashboardOverlay Extends TUIContainer
	Method HasOpaqueBackground:Int() Override
		Return _HasSolidContainerFill()
	End Method
End Type

Function Measure(panel:TESP32RGBDisplay, visible:Int, culling:Int, rows:Int, hashes:UInt[], damage:Long[], suppress:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local bench:TUIFrameBenchmark
	Local storage:Byte Ptr
	If rows Then
		storage = AllocateStrip(rows * target.back.Stride())
		If Not storage Or IsPSRAM(storage) Then RuntimeError "Internal strip allocation"
		Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(), rows, target.PreferredPixelFormat(), storage)
		Local ui:TScanoutStripUI = New TScanoutStripUI
		ui.renderer = TPartial2DRenderer.CreateWithBuffer(target, buffer)
		If Not ui.renderer Then RuntimeError "Strip renderer initialization"
		ui.Initialize(ui.renderer.Graphics(), target, TUIFrameBenchmark.CreateTheme())
		bench = TUIFrameBenchmark.CreateWithContext(target, target.back, ui)
	Else
		bench = TUIFrameBenchmark.Create(target, target.back)
	End If
	If Not bench Then RuntimeError "Dashboard initialization"
	bench.ui.SetOverlayCulling(culling)
	bench.ui.SetOverlayDamageSuppression(suppress)
	If visible Then
		Local box:TDashboardOverlay = New TDashboardOverlay
		box.SetBackgroundVisible(True)
		box.Style().background = $203040
		box.Style().cornerRadius = 0
		box.Label("Paused")
		Local gauge:TUIArcGauge = bench.loadGauge
		Local offset:Int
		If visible = 2 Then offset = gauge.Width() / 2
		If Not bench.ui.ShowOverlay(box, gauge.X() + offset, gauge.Y(), gauge.Width() - offset, gauge.Height()) Then RuntimeError "Overlay setup"
		If Not bench.ui.Present() Then RuntimeError "Overlay presentation"
	End If
	For Local c:Int = 1 To 2
		If (suppress Or visible = 2) And c = 2 Then Exit
		bench.ConfigureCase(c)
		For Local sample:Int = -2 Until Samples
			CollectObjects()
			target.swaps = 0
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local prep:ULong, render:ULong, present:ULong, regions:Int, pixels:Long
			Local start:ULong = MonotonicMicroseconds()
			bench.ExecuteFrame(c, prep, render, present, regions, pixels)
			Local elapsed:ULong = MonotonicMicroseconds() - start
			If target.swaps <> 1 Then RuntimeError "Unexpected swap count"
			If sample < 0 Then Continue
			Local hash:UInt = FrameHash(target.back.Pixels(), target.back.Size())
			Local slot:Int = (c-1)*Samples + sample
			If culling Or rows Then
				If hashes[slot] <> hash Or (Not suppress And damage[slot] <> pixels) Or (suppress And pixels >= damage[slot]) Then RuntimeError "Overlay mismatch"
			Else
				hashes[slot] = hash
				damage[slot] = pixels
			End If
			Print "OVERLAY,visible=" + visible + ",cull=" + culling + ",suppress=" + suppress + ",rows=" + rows + ",case=" + bench.CaseName(c) + ",sample=" + sample + ..
				",pixels=" + pixels + ",render_us=" + render + ",total_us=" + elapsed + ",hash=" + hash
		Next
	Next
	If visible Then
		bench.ui.DismissOverlay()
		If Not bench.ui.Present() Then RuntimeError "Dismissal presentation"
	End If
	Local restored:UInt = FrameHash(target.back.Pixels(), target.back.Size())
	If Not visible And Not culling And Not rows Then hashes[Samples*2] = restored
	Print "RESTORE,visible=" + visible + ",rows=" + rows + ",suppress=" + suppress + ",hash=" + restored
	If hashes[Samples*2] <> restored Then RuntimeError "Restored dashboard mismatch"
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[Samples*2 + 1]
Local damage:Long[] = New Long[Samples*2]
For Local visible:Int = 0 To 2
	For Local rows:Int = 0 To 24 Step 24
		For Local culling:Int = 0 To 1
			Measure(panel, visible, culling, rows, hashes, damage)
			CollectObjects()
		Next
		If visible Then
			Measure(panel, visible, True, rows, hashes, damage, True)
			CollectObjects()
		End If
	Next
Next
Print "OVERLAY,verified"
While True
	Delay(1000)
Wend
