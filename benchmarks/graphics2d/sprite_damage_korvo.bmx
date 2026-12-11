' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "pivot_needle_scene.bmx"

' Separate = both pose rectangles in painter order, including any repeated pixels.
' Merged = one enclosing rectangle. Full = the complete dial.
Type TNeedleDamage
	Field x:Int[2], y:Int[2], w:Int[2], h:Int[2]
	Field count:Int, uniquePixels:Int
	Field planner:TSpriteDamagePlan

	Method Plan(scene:TNeedleScene, oldX:Int, oldY:Int, oldAngle:Int, strategy:Int)
		count = 1
		If strategy = 0 Then
			x[0] = 310; y[0] = 150; w[0] = 181; h[0] = 181
			uniquePixels = 181 * 181
			Return
		End If
		If strategy = 3 Then
			count = planner.PlanTransition(scene.sheet, 0, oldX, oldY, oldAngle, 0, scene.needleX, scene.needleY, scene.angle10)
			For Local i:Int = 0 Until count
				planner.Region(i, x[i], y[i], w[i], h[i])
			Next
			If count = 1 Then
				uniquePixels = w[0]*h[0]
				Return
			End If
			If count <> 2 Then RuntimeError "Missing test pose"
		Else
			If Not scene.sheet.RotatedFrameBounds(0, oldX, oldY, oldAngle, x[0], y[0], w[0], h[0]) Then RuntimeError "Old bounds"
			If Not scene.sheet.RotatedFrameBounds(0, scene.needleX, scene.needleY, scene.angle10, x[1], y[1], w[1], h[1]) Then RuntimeError "New bounds"
		End If
		If strategy = 1 Or strategy = 3 Then
			count = 2
			Local iw:Int = Max(0, Min(x[0]+w[0], x[1]+w[1]) - Max(x[0], x[1]))
			Local ih:Int = Max(0, Min(y[0]+h[0], y[1]+h[1]) - Max(y[0], y[1]))
			uniquePixels = w[0]*h[0] + w[1]*h[1] - iw*ih
		Else
			Local right:Int = Max(x[0]+w[0], x[1]+w[1]), bottom:Int = Max(y[0]+h[0], y[1]+h[1])
			x[0] = Min(x[0], x[1]); y[0] = Min(y[0], y[1])
			w[0] = right - x[0]; h[0] = bottom - y[0]
			uniquePixels = w[0]*h[0]
		End If
	End Method
End Type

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
Local scene:TNeedleScene = New TNeedleScene
scene.Prepare()
Local angles:Int[] = [0, 12, 375, 900, 900, 900, 3590, 10]
Local xs:Int[] = [400, 400, 400, 400, 400, 388, 400, 400]
Local ys:Int[] = [240, 240, 240, 240, 165, 315, 240, 240]
Local hashes:UInt[] = New UInt[angles.Length]
For Local i:Int = 0 Until angles.Length
	target.back.Clear(0)
	scene.angle10 = angles[i]; scene.needleX = xs[i]; scene.needleY = ys[i]
	scene.DrawScene(g, 310, 150, 181, 181)
	hashes[i] = FrameHash(target.back.Pixels(), target.back.Size())
Next
If hashes[0] <> 3959721867:UInt Or hashes[2] <> 1380385464:UInt Or hashes[3] <> 1773357811:UInt Then RuntimeError "Historical dial hash"

Local damage:TNeedleDamage = New TNeedleDamage
' Workload-specific equivalent pixels per scene replay (one strip or one direct rectangle).
Local directPlan:TSpriteDamagePlan = TSpriteDamagePlan.Create(panel, 32768)
Local stripPlan:TSpriteDamagePlan = TSpriteDamagePlan.Create(target, 4096, 24)
For Local sample:Int = 0 Until 3
	For Local strips:Int = 0 To 1
		If strips Then damage.planner = stripPlan Else damage.planner = directPlan
		For Local order:Int = 0 Until 4
			Local strategy:Int = (sample + order) Mod 4
			target.back.Clear(0)
			scene.angle10 = angles[0]; scene.needleX = xs[0]; scene.needleY = ys[0]; scene.solidStrip = False
			scene.DrawScene(g, 310, 150, 181, 181)
			If panel.Present(target.back) <= 0 Then RuntimeError "Initial swap"
			scene.solidStrip = strips
			For Local i:Int = 1 Until angles.Length
				scene.needleX = xs[i]; scene.needleY = ys[i]; scene.angle10 = angles[i]
				target.copiedBytes = 0
				' Collect the preceding serial report outside the measured frame.
				CollectObjects()
				If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
				Local start:ULong = MonotonicMicroseconds()
				damage.Plan(scene, xs[i-1], ys[i-1], angles[i-1], strategy)
				Local prepared:ULong = MonotonicMicroseconds()
				For Local r:Int = 0 Until damage.count
					If strips Then
						If partial.PresentRegionOnColor(scene, damage.x[r], damage.y[r], damage.w[r], damage.h[r], $102030) <= 0 Then RuntimeError "Strip copy"
					Else
						scene.DrawScene(g, damage.x[r], damage.y[r], damage.w[r], damage.h[r])
					End If
				Next
				Local rendered:ULong = MonotonicMicroseconds()
				If panel.PresentRegions(target.back, Varptr damage.x[0], Varptr damage.y[0], Varptr damage.w[0], Varptr damage.h[0], damage.count) <= 0 Then RuntimeError "Damage swap"
				Local elapsed:ULong = MonotonicMicroseconds() - start
				Local hash:UInt = FrameHash(target.back.Pixels(), target.back.Size())
				If hash <> hashes[i] Then RuntimeError "Frame mismatch " + i + " strategy " + strategy + " strips " + strips
				Print "DAMAGE,sample=" + sample + ",strips=" + strips + ",strategy=" + strategy + ",pose=" + i + ",regions=" + damage.count + ",pixels=" + damage.uniquePixels + ..
					",strip_bytes=" + target.copiedBytes + ",plan_us=" + (prepared-start) + ",render_us=" + (rendered-prepared) + ",total_us=" + elapsed + ",hash=" + hash
			Next
		Next
	Next
Next
Print "DAMAGE,verified"
scene.solidStrip = False
scene.needleX = 400; scene.needleY = 240
damage.planner = directPlan
While True
	Local oldAngle:Int = scene.angle10
	scene.angle10 = (oldAngle + 12) Mod 3600
	damage.Plan(scene, 400, 240, oldAngle, 3)
	For Local r:Int = 0 Until damage.count
		scene.DrawScene(g, damage.x[r], damage.y[r], damage.w[r], damage.h[r])
	Next
	If panel.PresentRegions(target.back, Varptr damage.x[0], Varptr damage.y[0], Varptr damage.w[0], Varptr damage.h[0], damage.count) <= 0 Then RuntimeError "Animation swap"
Wend
