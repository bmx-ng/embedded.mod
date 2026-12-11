' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import Embedded.UI.Rotation
Import "korvo_strip_benchmark_core.bmx"

Function CheckGroup(panel:TESP32RGBDisplay, rows:Int, hashes:UInt[])
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local ui:TScanoutStripUI = New TScanoutStripUI
	Local g:TEmbedded2DContext
	Local storage:Byte Ptr
	If rows Then
		storage = AllocateStrip(rows * target.back.Stride())
		If Not storage Then RuntimeError "Strip allocation"
		Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(), rows, target.PreferredPixelFormat(), storage)
		ui.renderer = TPartial2DRenderer.CreateWithBuffer(target, buffer)
		g = ui.renderer.Graphics()
	Else
		g = TEmbedded2DContext.Create(target.back, target)
	End If
	ui.Initialize(g, target, TUIFrameBenchmark.CreateTheme())
	Local group:TUIRotatedGroup = TUIRotatedGroup.Create(128, 96, ui.Theme())
	Local page:TUIRow = ui.Root().Row()
	page.SetHeight(180)
	group.SetSize(180, 180)
	page.Add(group)
	Local column:TUIColumn = group.Root().Column()
	column.Label("LOAD")
	Local gauge:TUIArcGauge = column.ArcGauge(0, 100, 30)
	gauge.SetHeight(65)
	If Not ui.Present() Then RuntimeError "Initial frame"
	For Local i:Int = 0 Until hashes.Length
		If i = 3 Then gauge.SetValue(78)
		group.SetRotation((i + 1) * 375)
		If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
		target.swaps = 0
		Local start:ULong = MonotonicMicroseconds()
		If Not ui.Render() Then RuntimeError "Missing damage"
		Local elapsed:ULong = MonotonicMicroseconds() - start
		If g.PresentDirty(target) <= 0 Or target.swaps <> 1 Then RuntimeError "Presentation failed"
		Local hash:UInt = FrameHash(target.back.Pixels(), target.back.Size())
		If rows And hash <> hashes[i] Then RuntimeError "Group mismatch"
		hashes[i] = hash
		Print "GROUP,rows=" + rows + ",angle10=" + ((i+1)*375) + ",render_us=" + elapsed + ",hash=" + hash
	Next
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Expected two scanout buffers"
Local hashes:UInt[] = New UInt[6]
CheckGroup(panel, 0, hashes)
CollectObjects()
CheckGroup(panel, 24, hashes)
Print "GROUP,verified"
While True
	Delay(1000)
Wend
