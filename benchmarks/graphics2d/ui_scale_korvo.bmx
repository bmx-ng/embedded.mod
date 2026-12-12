' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import Embedded.UI.Partial
Import Embedded.UI.Controls

Const ReferenceMode:Int = 0, FullMode:Int = 1, StripMode:Int = 2, AdaptiveMode:Int = 3

Function Measure(panel:TESP32RGBDisplay, mode:Int, hashes:UInt[], live:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local theme:TUITheme = TUIFrameBenchmark.CreateTheme()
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
	ui.Root().SetPaddingEdges(30,20,30,20)
	Local row:TUIRow = ui.Root().Row()
	row.SetSize(740,400)
	Local card:TUICard = row.Card("Temperature")
	card.SetSize(510,260)
	Local palette:TUISurfacePalette = TUISurfacePalette.Create($254e74,$19314d,GraphicsGradientVertical)
	card.SetSurfacePalette(palette)
	Local bar:TUIProgressBar = card.ProgressBar(-20,40,19)
	bar.SetSize(480,34)
	Local scale:TUILinearScale = card.Scale(-20,40,6,2)
	scale.SetSize(480,38)
	Local button:TUIButton = card.Button("Set point")
	button.SetSize(200,56)
	button.SetSurfacePalette(palette)
	Local axis:TUILinearScale = row.Scale(0,100,5,4,True)
	axis.SetSize(100,250)
	Local sample:Int
	Repeat
		Select sample
			Case 1
				button._SetPressed(True)
			Case 2
				button.SetEnabled(False)
			Case 3
				button.SetEnabled(True)
				button._SetPressed(False)
			Case 4
				card.SetEnabled(False)
			Case 5
				card.SetEnabled(True)
				scale.Configure(40,-20,4,3)
			Case 6
				scale.Configure(-20,40,6,2)
		End Select
		If mode = ReferenceMode Then ui.InvalidateAll()
		Local allocations:UInt = ArenaAllocationCount()
		If mode <= FullMode Then
			If Not ui.Render() Then RuntimeError "Missing direct update"
		Else
			If ui.Present() <= 0 Then RuntimeError "Missing tile update"
		End If
		If ArenaAllocationCount() <> allocations And sample > 0 Then RuntimeError "Paint allocated"
		If panel.Present(target.back) <= 0 Then RuntimeError "Scanout swap failed"
		Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
		If mode = ReferenceMode Then
			hashes[sample] = hash
			If sample = 3 Or sample = 6 Then
				If hash <> hashes[0] Then RuntimeError "Normal surface or scale did not restore"
			ElseIf sample And hash = hashes[0] Then
				RuntimeError "State did not change pixels"
			End If
			If sample = 2 And hash = hashes[1] Then RuntimeError "Disabled and pressed matched"
		ElseIf hash <> hashes[sample] Then
			RuntimeError "Scale hash mismatch"
		End If
		If Not live Then Print "SCALE,mode=" + mode + ",sample=" + sample + ",hash=" + hash
		sample :+ 1
		If live Then
			Delay(800)
			If sample = 7 Then sample = 1
		End If
	Until sample = 7
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[7]
For Local mode:Int = ReferenceMode To AdaptiveMode
	CollectObjects()
	Measure(panel,mode,hashes)
Next
Print "DASHBOARD,verified"
CollectObjects()
Measure(panel,AdaptiveMode,hashes,True)
