' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"

Extern "C"
	Function SetFillAccelerator(callback:Byte Ptr) = "bmx_embedded_display_set_fill_rgb565_accelerator"
End Extern

Function ReportBounds(name:String, widget:TUIWidget)
	Print "WIDGET,name=" + name + ",x=" + widget.X() + ",y=" + widget.Y() + ",w=" + widget.Width() + ",h=" + widget.Height()
End Function

Delay 3000
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Expected two scanout buffers"
SetFillAccelerator(Null)
Local hashes:UInt[] = New UInt[21], damage:Long[] = New Long[21]
Run(panel, 0, 0, hashes, damage, Null, True, 4096)

' Reproduce the same states, record the UI damage before rendering, then draw
' the entire screen. Check the preserved framebuffer outside the timed pass.
Local frame:TDisplayBuffer = panel.CreateBuffer()
Local scene:TUIFrameBenchmark = TUIFrameBenchmark.Create(panel, frame)
ReportBounds("network", scene.linkState)
ReportBounds("sensor", scene.sensorState)
ReportBounds("storage", scene.storageState)
ReportBounds("gauge", scene.loadGauge)
ReportBounds("chart", scene.history)
ReportBounds("progress", scene.progress)
For Local c:Int = 0 To 2
	scene.ConfigureCase(c)
	For Local sample:Int = -UIFrameBenchmarkWarmups Until UIFrameBenchmarkSamples
		scene.ApplyCase(c)
		If c = 1 And sample >= 0 Then
			For Local i:Int = 0 Until scene.ui.invalidCount
				Print "RECT,sample=" + sample + ",x=" + scene.ui.invalidX0[i] + ",y=" + scene.ui.invalidY0[i] + ..
					",w=" + (scene.ui.invalidX1[i]-scene.ui.invalidX0[i]) + ",h=" + (scene.ui.invalidY1[i]-scene.ui.invalidY0[i])
			Next
		End If
		scene.ui.InvalidateAll()
		If Not scene.ui.Render() Or scene.graphics.PresentDirty(panel) <= 0 Then RuntimeError "Full redraw failed"
		If c And sample >= 0 Then
			If FrameHash(frame.Pixels(), frame.Size()) <> hashes[c * UIFrameBenchmarkSamples + sample] Then RuntimeError "Partial versus full redraw mismatch"
		End If
		CollectObjects()
	Next
Next
Print "DAMAGE,verified"
Print "KORVO,done"
While True
	Delay 1000
Wend
