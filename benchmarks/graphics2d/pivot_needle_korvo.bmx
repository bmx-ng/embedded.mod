' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "pivot_needle_scene.bmx"

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Then RuntimeError "Panel init"
Local target:TScanoutTarget = New TScanoutTarget
target.panel = panel
target.back = panel.CreateBuffer()
Local g:TEmbedded2DContext = TEmbedded2DContext.Create(target.back, panel)
Local storage:Byte Ptr = AllocateStrip(24 * target.back.Stride())
If Not storage Then RuntimeError "Internal strip allocation"
Local strip:TDisplayBuffer = TDisplayBuffer.CreateExternal(800, 24, DisplayPixelFormatRGB565, storage)
Local partial:TPartial2DRenderer = TPartial2DRenderer.CreateWithBuffer(target, strip)
Local scene:TNeedleScene
Local angles:Int[] = [0, 375, 900, -1234, 1800, 2700, 3599]
Local hashes:UInt[] = [3959721867:UInt, 1380385464:UInt, 1773357811:UInt, 3030464528:UInt, 3342531067:UInt, 3262916531:UInt, 3959721867:UInt]
' 0 normal, 1 all masked, 2 all colour-keyed, 3 skip sprite.
For Local mode:Int = 0 To 3
	scene = New TNeedleScene
	scene.Prepare(mode)
	For Local i:Int = 0 Until angles.Length
		Local angle:Int = angles[i]
		If mode And angle <> 375 Then Continue
		For Local sample:Int = 1 To 3
			scene.angle10 = angle
			scene.needleUs = 0
			g.ResetViewport()
			g.SetClsColorValue(0)
			g.Cls()
			Local start:ULong = MonotonicMicroseconds()
			scene.DrawScene(g, 310, 150, 181, 181)
			Local directUs:ULong = MonotonicMicroseconds() - start
			Local directNeedleUs:ULong = scene.needleUs
			scene.needleUs = 0
			g.ResetViewport()
			Local expected:UInt = FrameHash(target.back.Pixels(), target.back.Stride() * 480)
			For Local pass:Int = 0 To 1
				scene.solidStrip = (sample + pass) & 1
				scene.needleUs = 0
				g.Cls()
				scene.backgroundUs = 0
				scene.hubUs = 0
				scene.outlineUs = 0
				scene.viewportUs = 0
				target.copyUs = 0
				start = MonotonicMicroseconds()
				Local result:Int
				If scene.solidStrip Then
					result = partial.PresentRegionOnColor(scene, 310, 150, 181, 181, $102030)
				Else
					result = partial.PresentRegion(scene, 310, 150, 181, 181)
				End If
				If result <= 0 Then RuntimeError "Strip transfer"
				Local stripUs:ULong = MonotonicMicroseconds() - start
				Local actual:UInt = FrameHash(target.back.Pixels(), target.back.Stride() * 480)
				If mode = 0 And actual <> hashes[i] Then RuntimeError "Historical hash mismatch at " + angle
				If actual <> expected Then RuntimeError "Strip mismatch at " + angle
				Print "NEEDLE,angle10=" + angle + ",mode=" + mode + ",sample=" + sample + ",hash=" + actual + ",direct_us=" + directUs + ",strip_copy_us=" + stripUs + ..
					",direct_needle_us=" + directNeedleUs + ",strip_needle_us=" + scene.needleUs + ..
					",background_us=" + scene.backgroundUs + ",outline_us=" + scene.outlineUs + ",hub_us=" + scene.hubUs + ..
					",viewport_us=" + scene.viewportUs + ",memcpy_us=" + target.copyUs + ",solid=" + scene.solidStrip
			Next
			scene.solidStrip = False
		Next
	Next
Next
scene = New TNeedleScene
scene.Prepare()
Print "NEEDLE,verified"
While True
	scene.angle10 = (scene.angle10 + 12) Mod 3600
	scene.DrawScene(g, 310, 150, 181, 181)
	If panel.PresentRegion(target.back, 310, 150, 181, 181) <= 0 Then RuntimeError "Panel swap"
Wend
