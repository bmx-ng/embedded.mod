' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D.Commands
Import "korvo_strip_benchmark_core.bmx"

Const SceneX:Int = 240, SceneY:Int = 152, SceneW:Int = 320, SceneH:Int = 176

Function RecordCards(list:TEmbeddedDrawList, g:TEmbedded2DContext, covered:Int)
	list.Clear()
	If Not list.AddRect(SceneX, SceneY, SceneW, SceneH, $152534) Then RuntimeError "Base capacity"
	For Local i:Int = 0 Until 2
		Local x:Int = SceneX + 12 + 152*i, y:Int = SceneY + 8
		If Not list.AddGradient(x, y, 144, 76, $243549, $34546b) Then RuntimeError "Gradient capacity"
		If Not g.BeginView(x, y, 144, 76) Then RuntimeError "Card view"
		g.SetColorValue($25d097)
		If Not list.AddArc(g, 40, 39, 26, 130, 270, 3) Then RuntimeError "Arc capacity"
		g.SetColorValue($f2ad45)
		If Not list.AddLine(g, 40, 39, 53, 20) Or Not list.AddLine(g, 77, 60, 131, 27) Then RuntimeError "Line capacity"
		g.SetColorValue($f4f4f4)
		If Not list.AddText(g, "72 kPa", 76, 12, 2) Then RuntimeError "Label capacity"
		g.EndView()
	Next
	Local coverY:Int = SceneY + 91
	If covered Then coverY = SceneY + 8
	For Local i:Int = 0 Until 2
		Local x:Int = SceneX + 12 + 152*i
		If Not list.AddRect(x, coverY, 144, 76, $38445b) Then RuntimeError "Cover capacity"
		g.SetColorValue($ffffff)
		If Not list.AddText(g, "Standby", x + 12, coverY + 25, 2) Then RuntimeError "Overlay capacity"
	Next
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local target:TScanoutTarget = New TScanoutTarget
target.panel = panel
target.back = panel.CreateBuffer()
Local g:TEmbedded2DContext = TEmbedded2DContext.Create(target.back, panel)
Local storage:Byte Ptr = AllocateStrip(24 * target.back.Stride())
If Not storage Then RuntimeError "Strip allocation"
Local strip:TDisplayBuffer = TDisplayBuffer.CreateExternal(800, 24, DisplayPixelFormatRGB565, storage)
Local partial:TPartial2DRenderer = TPartial2DRenderer.CreateWithBuffer(target, strip)
g.SetFont(Spleen5x8Font())
g.SetAntialiasing(True)
Local lists:TEmbeddedDrawList[2]
For Local mode:Int = 0 To 1
	Local before:ULong = ArenaUsed()
	lists[mode] = TEmbeddedDrawList.Create(15, mode*2)
	Local bytes:ULong = ArenaUsed()-before
	Print "LIST,mode=" + mode + ",bytes=" + bytes
Next
target.back.Clear(0)
If panel.Present(target.back) <= 0 Then RuntimeError "Initial swap"
Local hashes:UInt[2]
For Local covered:Int = 0 To 1
	For Local strips:Int = 0 To 1
		For Local sample:Int = 0 Until 5
			For Local pass:Int = 0 To 1
				Local mode:Int = (sample + pass) & 1
				Local list:TEmbeddedDrawList = lists[mode]
				g.ResetViewport()
				RecordCards(list, g, covered)
				target.back.Clear(0)
				CollectObjects()
				Local allocations:UInt = ArenaAllocationCount()
				Local start:ULong = MonotonicMicroseconds()
				Local visible:Int = list.PrepareReplay()
				Local prepareUs:ULong = MonotonicMicroseconds()-start
				If visible <> 15 - mode*covered*10 Then RuntimeError "Unexpected visible commands " + visible
				If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
				start = MonotonicMicroseconds()
				If strips Then
					If partial.PresentRegion(list, SceneX, SceneY, SceneW, SceneH) <= 0 Then RuntimeError "Strip copy"
				Else
					g.SetViewport(SceneX, SceneY, SceneW, SceneH)
					list.DrawScene(g, SceneX, SceneY, SceneW, SceneH)
				End If
				Local renderUs:ULong = MonotonicMicroseconds()-start
				If ArenaAllocationCount() <> allocations Then RuntimeError "Replay allocation"
				If panel.PresentRegion(target.back, SceneX, SceneY, SceneW, SceneH) <= 0 Then RuntimeError "Swap"
				Local totalUs:ULong = MonotonicMicroseconds()-start
				Local hash:UInt = FrameHash(target.back.Pixels(), target.back.Size())
				If Not strips And Not sample And Not pass Then hashes[covered] = hash
				If hash <> hashes[covered] Then RuntimeError "Occlusion mismatch"
				Print "CULL,covered=" + covered + ",strips=" + strips + ",sample=" + sample + ",mode=" + mode + ",visible=" + visible + ..
					",prepare_us=" + prepareUs + ",render_us=" + renderUs + ",total_us=" + totalUs + ",hash=" + hash
			Next
		Next
	Next
Next
Print "CULL,verified"
While True
	Delay(1000)
Wend
