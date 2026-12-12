' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import Embedded.UI.Partial

Const ReferenceMode:Int = 0, FullMode:Int = 1, StripMode:Int = 2, AdaptiveMode:Int = 3

Function Measure(panel:TESP32RGBDisplay, mode:Int, axis:Int, hashes:UInt[], live:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local theme:TUITheme = TUIFrameBenchmark.CreateTheme()
	theme.progress.SetPadding(0)
	theme.progress.cornerRadius = 28
	theme.progress.background = $24364b
	theme.progressFill.background = $188cbe
	theme.progressFill.gradientEnd = $80e8af
	theme.progressFill.gradientAxis = axis
	Local ui:TUIContext
	Local storage:Byte Ptr
	If mode <= FullMode Then
		ui = TUIContext.CreateDisplayOnlyWithBuffer(target.back,target,theme)
	Else
		Local bytes:Int = target.back.Stride() * 24
		storage = AllocateStrip(bytes)
		If Not storage Or IsPSRAM(storage) Then RuntimeError "Missing SRAM workspace"
		If mode = AdaptiveMode Then
			ui = TPartialUIContext.CreateWithWorkspace(target,storage,bytes,theme)
		Else
			Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(),24,target.PreferredPixelFormat(),storage)
			ui = TPartialUIContext.CreateWithRenderer(TPartial2DRenderer.CreateWithBuffer(target,buffer),theme)
		End If
	End If
	If Not ui Then RuntimeError "UI creation failed"
	ui.Root().SetPaddingEdges(113,185,0,0)
	Local bar:TUIProgressBar = ui.Root().ProgressBar(0,100,0)
	bar.SetSize(561,87)
	If ui.Present() <= 0 Then RuntimeError "Initial UI present failed"
	If mode > FullMode And panel.Present(target.back) <= 0 Then RuntimeError "Initial swap failed"
	Local values:Int[] = [73,17,100,4,52,91,31,0]
	Local x:Int[UIInvalidRegionMaximum],y:Int[UIInvalidRegionMaximum],w:Int[UIInvalidRegionMaximum],h:Int[UIInvalidRegionMaximum]
	For Local natural:Int = 0 To 1
		Local sample:Int
		While sample < values.Length
			If Not live Then CollectObjects()
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local allocations:UInt = ArenaAllocationCount()
			Local start:ULong = MonotonicMicroseconds()
			bar.SetValue(values[sample])
			If mode = ReferenceMode Then
				ui.InvalidateAll()
			ElseIf Not natural Then
				ui.InvalidateRect(bar.X(),bar.Y(),bar.Width(),bar.Height())
			End If
			Local n:Int = ui.invalidCount
			For Local i:Int = 0 Until n
				x[i]=ui.invalidX0[i]; y[i]=ui.invalidY0[i]
				w[i]=ui.invalidX1[i]-x[i]; h[i]=ui.invalidY1[i]-y[i]
			Next
			If n <= 0 Then RuntimeError "Missing bar damage"
			If mode <= FullMode Then
				If Not ui.Render() Then RuntimeError "Render failed"
			ElseIf ui.Present() <= 0 Then
				RuntimeError "Partial replay failed"
			End If
			Local rendered:ULong = MonotonicMicroseconds()
			If panel.PresentRegions(target.back,x,y,w,h,n) <= 0 Then RuntimeError "Swap failed"
			Local done:ULong = MonotonicMicroseconds()
			If Not live Then
				If ArenaAllocationCount() <> allocations Then RuntimeError "Timed update allocated"
				Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
				Local slot:Int = axis*values.Length+sample
				If mode = ReferenceMode Then
					hashes[slot] = hash
				ElseIf hash <> hashes[slot] Then
					RuntimeError "Gradient hash mismatch: mode " + mode + " axis " + axis + " sample " + sample
				End If
				Print "BAR,mode=" + mode + ",axis=" + axis + ",natural=" + natural + ",value=" + values[sample] + ..
					",render_copy_us=" + (rendered-start) + ",total_us=" + (done-start) + ",hash=" + hash
			End If
			sample :+ 1
			If live Then
				Delay(180)
				If sample = values.Length Then sample = 0
			End If
		Wend
	Next
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[24]
For Local axis:Int = 0 To 2
	For Local mode:Int = ReferenceMode To AdaptiveMode
		CollectObjects()
		Measure(panel,mode,axis,hashes)
	Next
Next
Print "DASHBOARD,verified"
CollectObjects()
Measure(panel,AdaptiveMode,GraphicsGradientHorizontal,hashes,True)
