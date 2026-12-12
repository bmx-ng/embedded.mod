SuperStrict
Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.UI.Entry
Import Embedded.UI.Icons
Import Embedded.UI.Controls
Import Embedded.UI.Rotation
Import Embedded.UI.Partial
Import Embedded.Graphics2D.Commands

Type TTestOverlay Extends TUIColumn
End Type

Type TPaintCounter Extends TUIWidget
	Field calls:Int
	Method Draw(g:TEmbedded2DContext) Override
		calls :+ 1
		g.SetColorValue($ff0000)
		g.FillRect(X(), Y(), Width(), Height())
	End Method
End Type

Type TAssembledDisplay Extends TDisplay
	Field output:TDisplayBuffer
	Field submittedPixels:Int
	Field writes:Int
	Field fullRows:Int
	Field alignment:Int = 1
	Field failAt:Int
	Field pending:TDisplayBuffer
	Field dx:Int, dy:Int, dw:Int, dh:Int

	Method Width:Int()
		Return 39
	End Method
	Method Height:Int()
		Return 27
	End Method
	Method LocalRequiresFullRows:Int() Override
		Return fullRows
	End Method
	Method LocalRowAlignment:Int() Override
		Return alignment
	End Method
	Method PreferredPixelFormat:Int()
		Return output.Format()
	End Method
	Method SetEnabled:Int(enabled:Int)
		Return True
	End Method
	Method Capabilities:Int()
		Return DisplayCapabilityLocalPresent | DisplayCapabilityQueuedLocalPresent
	End Method
	Method BeginLocalRegion:Int(buffer:TDisplayBuffer, x:Int, y:Int, width:Int, height:Int) Override
		If pending Then RuntimeError "Concurrent submission"
		pending = buffer
		dx = x
		dy = y
		dw = width
		dh = height
		Return True
	End Method
	Method FinishLocalRegion:Int() Override
		If Not pending Then RuntimeError "Double completion"
		Local result:Int = PresentLocalPixels(pending.Pixels(), pending.Stride(), pending.Format(), dx, dy, dw, dh)
		pending = Null
		Return result
	End Method
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int)
		RuntimeError "Unexpected full-raster submission"
	End Method
	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int)
		If fullRows And (x <> 0 Or width <> Self.Width()) Then RuntimeError "Incomplete physical row"
		If y Mod alignment Or ((y + height) Mod alignment And y + height <> Self.Height()) Then RuntimeError "Unaligned transfer"
		writes :+ 1
		submittedPixels :+ width * height
		If writes = failAt Then Return DisplayErrorGeneric
		For Local row:Int = 0 Until height
			Local source:Byte Ptr = pixels + row * stride
			For Local col:Int = 0 Until width
				If format = DisplayPixelFormatMono1 Then
					output.SetPixel(x + col, y + row, UInt(source[col Shr 3] & ($80 Shr (col & 7))))
				Else
					Local dest:Byte Ptr = output.Pixels() + (y + row) * output.Stride() + (x + col) * 2
					dest[0] = source[col * 2]
					dest[1] = source[col * 2 + 1]
				End If
			Next
		Next
		Return True
	End Method
End Type

Function Compare(actual:TDisplayBuffer, expected:TDisplayBuffer)
	For Local y:Int = 0 Until actual.Height()
		For Local x:Int = 0 Until actual.Width()
			If actual.Pixel(x, y) <> expected.Pixel(x, y) Then RuntimeError "Pixel mismatch at " + x + "," + y
			If actual.Format() = DisplayPixelFormatRGB565BE And expected.Format() = DisplayPixelFormatRGB565 Then
				Local wire:Byte Ptr = actual.Pixels() + y * actual.Stride() + x * 2
				Local native:Byte Ptr = expected.Pixels() + y * expected.Stride() + x * 2
				If wire[0] <> native[1] Or wire[1] <> native[0] Then RuntimeError "Wire order mismatch"
			End If
		Next
	Next
End Function

Type TRotationScene Implements IEmbedded2DScene
	Field asset:Byte[] = New Byte[32 + 18]
	Field image:TEmbeddedImage
	Field sheet:TEmbeddedSpriteSheet
	Field angle10:Int

	Method Prepare()
		asset[0] = 69; asset[1] = 66; asset[2] = 73; asset[3] = 49
		asset[4] = 1; asset[8] = 3; asset[10] = 2
		asset[12] = DisplayPixelFormatRGB888; asset[16] = 9; asset[20] = 32
		For Local i:Int = 0 Until 6
			asset[32 + 3 * i] = 35 * (i + 1)
		Next
		image = TEmbeddedImage.Create(Varptr asset[0], asset.Length)
		sheet = TEmbeddedSpriteSheet.Create(image, [TEmbeddedSpriteFrame.Create(1, 0, 2, 2, 7, 6, 4, 1, 2, 4)])
	End Method

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		g.SetClsColorValue($245038)
		g.Cls()
		g.SetColorValue($ffffff)
		g.DrawImageRotated(image, 6, 6, 1, 0, angle10)
		If g.BeginView(3, 2, 17, 20, 270) Then
			g.SetColorValue($d0e080)
			sheet.DrawRotated(g, 0, 8, 9, angle10, ImageFlipX | ImageFlipY, 176, $460000)
			g.EndView()
		End If
	End Method
End Type

Type TMovingSprites Extends TRotationScene
	Field frame:Int = -1
	Field px:Int, py:Int

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int) Override
		g.SetViewport(x, y, width, height)
		g.SetColorValue($285080)
		g.FillRect(0, 0, g.Width(), g.Height())
		g.SetColorValue($ffffff)
		g.DrawImage(image, 7, 8)
		sheet.DrawRotated(g, frame, px, py, angle10, ImageFlipX, 170, $460000)
		g.DrawImage(image, 8, 9, ImageFlipY, 140, $230000)
	End Method
End Type

Function CheckMovingDamage(display:TAssembledDisplay, renderer:TPartial2DRenderer, g:TEmbedded2DContext, full:TDisplayBuffer)
	Local scene:TMovingSprites = New TMovingSprites
	scene.Prepare()
	Local tracker:TEmbedded2DContext = TEmbedded2DContext.Create(full, display)
	tracker.SetDirtyTracking(True)
	If renderer.PresentRegion(scene, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Initial sprite background"
	Local poses:Int[] = [0, 3595, 5, 375, -900, 1800, 0]
	Local xs:Int[] = [4, 5, 6, 7, 19, -2, -2]
	Local ys:Int[] = [10, 10, 10, 9, 17, 4, 4]
	For Local i:Int = 0 Until poses.Length
		Local index:Int = 0
		If i = poses.Length - 1 Then index = -1
		tracker.ResetDirty()
		Local count:Int = scene.sheet.InvalidateRotatedTransition(tracker, scene.frame, scene.px, scene.py, scene.angle10, ..
			index, xs[i], ys[i], poses[i])
		If count <> Int(scene.frame >= 0) + Int(index >= 0) Then RuntimeError "Pose count"
		scene.frame = index; scene.px = xs[i]; scene.py = ys[i]; scene.angle10 = poses[i]
		For Local r:Int = 0 Until tracker.DirtyRegionCount()
			Local x:Int, y:Int, w:Int, h:Int, ax:Int, ay:Int, bx:Int, by:Int
			tracker.DirtyRegion(r, x, y, w, h)
			tracker.PhysicalToScreen(x, y, ax, ay)
			tracker.PhysicalToScreen(x+w-1, y+h-1, bx, by)
			If renderer.PresentRegion(scene, Min(ax,bx), Min(ay,by), Abs(ax-bx)+1, Abs(ay-by)+1) <= 0 Then RuntimeError "Sprite damage"
		Next
		scene.DrawScene(g, 0, 0, g.Width(), g.Height())
		Compare(display.output, full)
	Next
End Function

Function CheckDamagePlan(display:TAssembledDisplay, renderer:TPartial2DRenderer, rows:Int)
	Local scene:TRotationScene = New TRotationScene
	scene.Prepare()
	Local sheet:TEmbeddedSpriteSheet = TEmbeddedSpriteSheet.CreateGrid(scene.image, 1, 1)
	Local direct:TSpriteDamagePlan = TSpriteDamagePlan.Create(display, 1)
	If direct.PlanTransition(sheet, 0, 0, 0, 0, 0, 2, 0, 0) <> 1 Then RuntimeError "Merge tie"
	If direct.PlanTransition(sheet, 0, 0, 0, 0, 0, 3, 0, 0) <> 2 Then RuntimeError "Separate direct damage"
	Local l:Int, t:Int, w:Int, h:Int
	If direct.PlanTransition(sheet, 0, -5, -1, 0, -1, 0, 0, 0) Or direct.Region(0, l, t, w, h) Or w Or h Then RuntimeError "Empty reused plan"
	Local trimmed:TEmbeddedSpriteSheet = TEmbeddedSpriteSheet.CreateGrid(scene.image, 3, 2)
	If direct.PlanTransition(trimmed, -1, 0, 0, 0, 0, -1, -1, 0) <> 1 Or Not direct.Region(0, l, t, w, h) Then RuntimeError "Clipped appearance"
	If l Or t Or w <> 2 Or h <> 1 Then RuntimeError "Clipped footprint"

	' Compare the planner with actual transmitted area and callback count,
	' including reverse orientations, incomplete bottom pages and whole-row panels.
	Local x1:Int = display.LogicalWidth() - 1, y1:Int = display.LogicalHeight() - 1
	Local xs:Int[] = [3, 3, x1, x1, 4], ys:Int[] = [4, y1, 3, y1, 3]
	For Local fullRows:Int = 0 To 1
		display.fullRows = fullRows
		For Local budget:Int = EachIn [0, 8, 128]
			Local planner:TSpriteDamagePlan = TSpriteDamagePlan.Create(display, budget, rows)
			For Local i:Int = 0 Until xs.Length
				Local x:Int = xs[i], y:Int = ys[i]
				display.submittedPixels = 0; display.writes = 0
				If renderer.PresentRegion(scene, 3, 3, 1, 1) <= 0 Or renderer.PresentRegion(scene, x, y, 1, 1) <= 0 Then RuntimeError "Separate probe"
				Local separate:Int = display.submittedPixels + budget * display.writes
				display.submittedPixels = 0; display.writes = 0
				If renderer.PresentRegion(scene, 3, 3, x-2, y-2) <= 0 Then RuntimeError "Merged probe"
				Local expected:Int = 1
				If display.submittedPixels + budget * display.writes > separate Then expected = 2
				If planner.PlanTransition(sheet, 0, 3, 3, 0, 0, x, y, 0) <> expected Then RuntimeError "Strip cost choice"
				If Not planner.Region(0, l, t, w, h) Or l <> 3 Or t <> 3 Then RuntimeError "First planned region"
				If expected = 1 Then
					If w <> x-2 Or h <> y-2 Then RuntimeError "Merged bounds"
				Else
					If w <> 1 Or h <> 1 Or Not planner.Region(1, l, t, w, h) Then RuntimeError "Separate bounds"
					If l <> x Or t <> y Or w <> 1 Or h <> 1 Then RuntimeError "Second planned region"
				End If
			Next
		Next
	Next
	display.fullRows = False
End Function

Function CheckOcclusion(display:TAssembledDisplay, renderer:TPartial2DRenderer, g:TEmbedded2DContext, full:TDisplayBuffer)
	Local scene:TRotationScene = New TRotationScene
	scene.Prepare()
	Local sheet:TEmbeddedSpriteSheet = TEmbeddedSpriteSheet.CreateGrid(scene.image, 3, 2)
	Local unsafeCover:TEmbeddedDrawList = TEmbeddedDrawList.Create(4, 3)
	unsafeCover.AddRect(12, 5, 1, 1, $00ff00)
	unsafeCover.AddSprite(sheet, 0, 11, 4, $ffffff, 0, 128, $460000)
	unsafeCover.AddGradient(11, 4, 3, 2, $f0f0f0, $707070)
	unsafeCover.AddRect(12, 5, 2147483647, 1, $ff0000)
	If unsafeCover.PrepareReplay() <> 4 Then RuntimeError "Unproven cover"
	Local references:TDisplayBuffer[2]
	For Local shift:Int = 0 To 1
		references[shift] = TDisplayBuffer.Create(display.Width(), display.Height(), full.Format())
	Next
	For Local budget:Int = 0 To 2
		Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(11, budget)
		For Local shift:Int = 0 To 1
			list.Clear()
			g.ResetViewport()
			list.AddRect(0, 0, g.Width(), g.Height(), $285080)
			list.AddGradient(2, 2, 7, 7, $ffffff, $807000)
			If Not g.BeginView(2, 2, 7, 7, 90) Then RuntimeError "Culling view"
			g.SetAntialiasing(True)
			g.SetColorValue($00ff00)
			list.AddLine(g, -2, -3, 7, 6)
			list.AddArc(g, 3, 3, 3, 0, 200)
			g.SetFont(Spleen5x8Font())
			list.AddText(g, "9", 0, 0)
			g.EndView()
			list.AddSprite(sheet, 0, 14, 3)
			' This line protrudes one pixel from the second cover.
			list.AddLine(g, 11, 5, 18, 5)
			If list.PrepareReplay() <> 7 Then RuntimeError "Premature cull"
			list.AddRect(2 + shift * 18, 2, 7, 7, $202020)
			list.AddRect(12, 2, 8, 8, $753678)
			' Neither a keyed sprite nor a gradient is a solid coverage proof.
			list.AddSprite(sheet, 0, 10, 5, $ffffff, ImageFlipX, 128, $460000)
			list.AddGradient(9, 8, 10, 4, $567894, $abcd00)
			If list.AddRect(1, 1, 2, 2, 0) Then RuntimeError "Culling capacity"
			Local expected:Int = 11
			If budget And Not shift Then expected :- 4
			If budget = 2 Then expected :- 1
			' Compare against the ordinary painter-ordered list on both fresh and reused slots.
			If budget = 0 Then
				Local oracle:TEmbedded2DContext = TEmbedded2DContext.Create(references[shift], display)
				list.DrawScene(oracle, 0, 0, g.Width(), g.Height())
			End If
			If renderer.PresentRegion(list, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Culling replay"
			If list.Count() <> 11 Or list.PrepareReplay() <> expected Then RuntimeError "Culling table size"
			Compare(display.output, references[shift])
			display.output.FillRect(4, 4, 5, 6, $ff2870)
			Local ax:Int, ay:Int, bx:Int, by:Int
			g.PhysicalToScreen(4, 4, ax, ay)
			g.PhysicalToScreen(8, 9, bx, by)
			If renderer.PresentRegion(list, Min(ax,bx), Min(ay,by), Abs(bx-ax)+1, Abs(by-ay)+1) <= 0 Then RuntimeError "Culling damage"
			Compare(display.output, references[shift])
		Next
	Next
End Function

Function CheckRotationPositions()
	Local scene:TRotationScene = New TRotationScene
	scene.Prepare()
	Local raster:TDisplayBuffer = TDisplayBuffer.Create(16, 16, DisplayPixelFormatRGB888)
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(raster)
	g.SetColorValue($ffffff)
	g.SetDirtyTracking(True)
	For Local angle:Int = EachIn [375, 900, -3225]
		raster.Clear(0)
		g.ResetDirty()
		g.DrawImageRotated(scene.image, 6, 6, 1, 0, angle)
		Local left:Int, top:Int, width:Int, height:Int
		If Not g.DirtyRect(left, top, width, height) Then RuntimeError "No rotated damage"
		Local rows:String[] = ["1..", "42.", "563"]
		If angle = 900 Then rows = ["41.", "52.", "63."]
		For Local y:Int = 0 Until 16
			For Local x:Int = 0 Until 16
				Local value:UInt
				If x >= 5 And x <= 7 And y >= 5 And y <= 7 Then
					Local digit:Int = rows[y - 5][x - 5]
					If digit >= 49 Then value = UInt(35 * (digit - 48)) Shl 16
				End If
				If value And (x < left Or x >= left + width Or y < top Or y >= top + height) Then RuntimeError "Rotated damage misses pixel"
				If raster.Pixel(x, y) <> value Then RuntimeError "Rotated position " + angle + " at " + x + "," + y
			Next
		Next
	Next
	' Trim placement puts the handle two columns left and three rows below stored pixel (0,0).
	raster.Clear(0)
	scene.sheet.DrawRotated(g, 0, 6, 6, 900)
	If raster.Pixel(9, 8) <> $460000 Or raster.Pixel(8, 9) <> $d20000 Then RuntimeError "Trimmed pivot"
	Local left:Int, top:Int, w:Int, h:Int
	If Not scene.sheet.RotatedFrameBounds(0, -3, -7, 3600, left, top, w, h) Or left <> -1 Or top <> -10 Or w <> 2 Or h <> 2 Then RuntimeError "Trimmed zero-degree bounds"
	If Not scene.sheet.RotatedFrameBounds(0, 6, 6, -2700, left, top, w, h) Or left <> 8 Or top <> 8 Or w <> 2 Or h <> 2 Then RuntimeError "Quarter-turn bounds"
	If scene.sheet.RotatedFrameBounds(-1, 0, 0, 0, left, top, w, h) Or w Or h Then RuntimeError "Missing frame bounds"

End Function

Function CheckNativeRotation(sourceFormat:Int, destFormat:Int)
	Local scene:TRotationScene = New TRotationScene
	scene.Prepare()
	Local key:UInt = $460000
	If sourceFormat = DisplayPixelFormatRGB565 Then
		scene.asset[12] = sourceFormat
		scene.asset[16] = 6
		For Local i:Int = 0 Until 6
			scene.asset[32 + i * 2] = 31 - i
			scene.asset[33 + i * 2] = i * 8
		Next
		scene.image = TEmbeddedImage.Create(Varptr scene.asset[0], scene.asset.Length)
		key = $0800f7
	End If
	Local bytes:Byte[] = New Byte[1 + 9 * 19]
	Local raster:TDisplayBuffer = TDisplayBuffer.CreateExternal(9, 9, destFormat, Varptr bytes[1], 19)
	Local reference:TDisplayBuffer = TDisplayBuffer.Create(9, 9, DisplayPixelFormatRGB888)
	Local actual:TEmbedded2DContext = TEmbedded2DContext.Create(raster)
	Local expected:TEmbedded2DContext = TEmbedded2DContext.Create(reference)
	For Local angle:Int = EachIn [0, 375, -900]
		raster.Clear($ffffff)
		reference.Clear($ffffff)
		actual.DrawImageRegionRotated(scene.image, 4, 4, 1, 0, 2, 2, -1, 1, angle, ImageFlipX | ImageFlipY, 255, key)
		expected.DrawImageRegionRotated(scene.image, 4, 4, 1, 0, 2, 2, -1, 1, angle, ImageFlipX | ImageFlipY, 255, key)
		For Local y:Int = 0 Until 9
			For Local x:Int = 0 Until 9
				Local rgb:UInt = reference.Pixel(x, y)
				Local packed:UInt = ((rgb Shr 8) & $f800) | ((rgb Shr 5) & $07e0) | ((rgb Shr 3) & 31)
				Local offset:Int = 1 + y * 19 + x * 2
				Local be:Int = destFormat = DisplayPixelFormatRGB565BE
				If bytes[offset + be] <> (packed & 255) Or bytes[offset + 1 - be] <> (packed Shr 8) Then RuntimeError "Native rotated sample"
			Next
		Next
	Next
End Function

Type TPartialScene Implements IEmbedded2DScene
	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		g.SetClsColorValue($305080)
		g.Cls()
		g.SetColorValue($ff8000)
		g.SetFont(Spleen5x8Font())
		g.DrawText("Replay", 1, 17)
		g.DrawLine(2, 1, 28, 26)
		g.FillRoundRect(4, 3, 17, 19, 4)
		g.SetColorValue($00ef10)
		g.DrawArc(18, 15, 8, 35, 230, 2)
		If g.BeginView(3, 5, 16, 18, 90) Then
			g.DrawRect(1, 2, 12, 15)
			g.FillCircle(7, 9, 4)
			g.EndView()
		End If
	End Method
End Type

Function Exercise(format:Int, rotation:Int, buffers:Int)
	Local display:TAssembledDisplay = New TAssembledDisplay
	display.output = TDisplayBuffer.Create(39, 27, format)
	display.SetOrientation(rotation)
	Local rows:Int = 5
	If format = DisplayPixelFormatMono1 Then
		display.alignment = 8
		If TPartial2DRenderer.Create(display, rows, buffers) Then RuntimeError "Invalid page buffer accepted"
		rows = 8
	End If
	Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(display, rows, buffers)
	If renderer.BufferBytes() <> DisplayMinimumStride(39, format) * rows * buffers Then RuntimeError "Strip size"
	Local scene:TPartialScene = New TPartialScene
	Local referenceFormat:Int = format
	If format = DisplayPixelFormatRGB565BE Then referenceFormat = DisplayPixelFormatRGB565
	Local full:TDisplayBuffer = TDisplayBuffer.Create(display.Width(), display.Height(), referenceFormat)
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(full, display)
	scene.DrawScene(g, 0, 0, g.Width(), g.Height())
	If renderer.PresentRegion(scene, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Replay failed"
	Compare(display.output, full)
	CheckMovingDamage(display, renderer, g, full)
	CheckDamagePlan(display, renderer, rows)
	CheckOcclusion(display, renderer, g, full)
	Local rotationScene:TRotationScene = New TRotationScene
	rotationScene.Prepare()
	For Local angle:Int = EachIn [0, 375, 900, -1234, 1800, 2700, 3599]
		rotationScene.angle10 = angle
		rotationScene.DrawScene(g, 0, 0, g.Width(), g.Height())
		If renderer.PresentRegion(rotationScene, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Rotation replay"
		Compare(display.output, full)
	Next
	Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(3)
	' A foreground command leaves the rest of each reused strip at its initial colour.
	If Not list.AddRect(2, 4, 7, 13, 0) Then RuntimeError "Foreground command"
	For Local background:UInt = EachIn [$3465a4:UInt, 0:UInt, $ffffff:UInt]
		full.Clear(background)
		g.SetColorValue(0)
		g.FillRect(2, 4, 7, 13)
		If renderer.PresentRegionOnColor(list, 0, 0, g.Width(), g.Height(), background) <= 0 Then RuntimeError "Background replay"
		Compare(display.output, full)
	Next
	' Reconstruct odd-sized damage, including the page-expanded Mono1 edges.
	If renderer.PresentRegionOnColor(list, 5, 3, 4, 9, $ffffff) <= 0 Then RuntimeError "Partial background replay"
	Compare(display.output, full)
	list.Clear()
	If Not list.AddRect(0, 0, g.Width(), g.Height(), $ff0000) Then RuntimeError "Background"
	list.AddRect(2, 1, 13, 17, $000000)
	list.AddRect(0, 6, g.Width(), 7, $00ff00)
	If list.AddRect(0, 0, 1, 1, $ffffff) Or list.Count() <> 3 Then RuntimeError "Capacity"
	g.SetColorValue($ff0000)
	g.FillRect(0, 0, g.Width(), g.Height())
	g.SetColorValue(0)
	g.FillRect(2, 1, 13, 17)
	g.SetColorValue($00ff00)
	g.FillRect(0, 6, g.Width(), 7)
	If renderer.PresentRegion(list, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "List replay"
	Compare(display.output, full)
	list.Clear()
	If list.Count() Or Not list.AddRect(0, 0, 2, 2, 0) Then RuntimeError "Reuse"
	list.Clear()
	If Not list.AddGradient(0, 0, g.Width(), g.Height(), $ff0000, $0000ff) Then RuntimeError "Gradient"
	For Local row:Int = 0 Until g.Height()
		Local span:Int = g.Height() - 1
		g.SetColor((255 * (span - row) + span / 2) / span, 0, (255 * row + span / 2) / span)
		g.FillRect(0, row, g.Width(), 1)
	Next
	If renderer.PresentRegion(list, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Gradient replay"
	Compare(display.output, full)
	Local asset:Byte[] = New Byte[44]
	asset[0] = 69
	asset[1] = 66
	asset[2] = 73
	asset[3] = 49
	asset[4] = 1
	asset[8] = 2
	asset[10] = 2
	asset[12] = DisplayPixelFormatRGB888
	asset[16] = 6
	asset[20] = 32
	asset[32] = 255
	asset[36] = 255
	asset[40] = 255
	Local image:TEmbeddedImage = TEmbeddedImage.Create(Varptr asset[0], asset.Length)
	Local sheet:TEmbeddedSpriteSheet = TEmbeddedSpriteSheet.CreateGrid(image, 2, 2)
	list.Clear()
	list.AddRect(0, 0, g.Width(), g.Height(), $206080)
	If Not list.AddSprite(sheet, 0, 5, 4, $ffffff, ImageFlipX, 164, 0) Then RuntimeError "Sprite append"
	list.AddSprite(sheet, 0, 6, 4)
	g.SetColorValue($206080)
	g.FillRect(0, 0, g.Width(), g.Height())
	g.SetColorValue($ffffff)
	sheet.Draw(g, 0, 5, 4, ImageFlipX, 164, 0)
	sheet.Draw(g, 0, 6, 4)
	If renderer.PresentRegion(list, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Sprite replay"
	Compare(display.output, full)
	If renderer.PresentRegion(list, 5, 3, 4, 9) <= 0 Then RuntimeError "Page reconstruction failed"
	Compare(display.output, full)
	display.fullRows = True
	If renderer.PresentRegion(list, 5, 3, 4, 9) <= 0 Then RuntimeError "Full row reconstruction failed"
	Compare(display.output, full)
	display.fullRows = False
	CheckPartialUI(display, full, TPartialUIContext.CreatePartial(display, rows, Null, buffers))
	If buffers = 1 Then
		CheckPartialUI(display, full, TPartialUIContext.CreatePartial(display, rows, Null, 1, True))
	ElseIf TPartialUIContext.CreatePartial(display, rows, Null, buffers, True) Then
		RuntimeError "Adaptive UI accepted two buffers"
	End If
End Function

Function CheckPartialUI(display:TAssembledDisplay, full:TDisplayBuffer, partial:TUIContext)
	If Not partial Then RuntimeError "Partial UI creation failed"
	display.writes = 0
	Local reference:TUIContext = TUIContext.CreateWithBuffer(full, display)
	reference.SetOverlayCulling(False)
	reference.SetOverlayDamageSuppression(False)
	Local live:TUIProgressBar = partial.Root().ProgressBar(0, 100, 20)
	Local model:TUIProgressBar = reference.Root().ProgressBar(0, 100, 20)
	display.failAt = 2
	If partial.Present() <> DisplayErrorGeneric Then RuntimeError "Missing transfer error"
	If partial.Present() <= 0 Then RuntimeError "Retry failed"
	reference.Render()
	Compare(display.output, reference.frame)
	live.SetValue(80)
	model.SetValue(80)
	If partial.Present() <= 0 Then RuntimeError "Damage failed"
	reference.Render()
	Compare(display.output, reference.frame)
	Local writes:Int = display.writes
	partial.Present()
	If display.writes <> writes Then RuntimeError "Undamaged UI submitted pixels"
	Local overlay:TUIColumn = New TTestOverlay
	Local other:TUIColumn = New TTestOverlay
	overlay.SetBackgroundVisible(True)
	other.SetBackgroundVisible(True)
	overlay.Style().cornerRadius = 0
	other.Style().cornerRadius = 0
	partial.ShowOverlay(overlay, live.X(), live.Y(), live.Width(), live.Height())
	reference.ShowOverlay(other, model.X(), model.Y(), model.Width(), model.Height())
	partial.Present()
	reference.Render()
	writes = display.writes
	live.SetValue(30)
	model.SetValue(30)
	partial.Present()
	If display.writes <> writes Then RuntimeError "Hidden progress update submitted a strip"
	reference.Render()
	Compare(display.output, reference.frame)
	partial.DismissOverlay()
	reference.DismissOverlay()
	partial.Present()
	reference.Render()
	Compare(display.output, reference.frame)
	overlay.Label("A")
	other.Label("A")
	partial.ShowOverlay(overlay, 4, 4, 18, 15)
	reference.ShowOverlay(other, 4, 4, 18, 15)
	overlay.SetBackgroundVisible(True)
	other.SetBackgroundVisible(True)
	For Local radius:Int = 0 To 3
		overlay.Style().cornerRadius = radius
		other.Style().cornerRadius = radius
		partial.InvalidateAll()
		reference.InvalidateAll()
		If partial.Present() <= 0 Then RuntimeError "Overlay style replay"
		reference.Render()
		Compare(display.output, reference.frame)
	Next
	partial.Toast("Hi", 60000)
	reference.Toast("Hi", 60000)
	If partial.Present() <= 0 Then RuntimeError "Overlay presentation failed"
	reference.Render()
	Compare(display.output, reference.frame)
	partial.DismissOverlay()
	reference.DismissOverlay()
	partial.Present()
	reference.Render()
	Compare(display.output, reference.frame)
	partial.SetRegionSetupCost(1)
	partial.InvalidateRect(0, 0, 1, 1)
	partial.InvalidateRect(2, 0, 1, 1)
	If partial.invalidCount <> 1 Then RuntimeError "One-pixel gap should merge"
	partial.Present()
	partial.SetRegionSetupCost(0)
	partial.InvalidateRect(0, 0, 1, 1)
	partial.InvalidateRect(2, 0, 1, 1)
	If partial.invalidCount <> 2 Then RuntimeError "Zero budget should keep gap"

End Function

Function CheckOverlayTrim(x:Int, y:Int, width:Int, height:Int, budget:Int, expectTrim:Int)
	Local frame:TDisplayBuffer = TDisplayBuffer.Create(23, 17, DisplayPixelFormatRGB565)
	Local ui:TUIContext = TUIContext.CreateWithBuffer(frame)
	Local overlay:TTestOverlay = New TTestOverlay
	overlay.SetBackgroundVisible(True)
	overlay.Style().cornerRadius = 0
	ui.SetRegionSetupCost(budget)
	ui.ShowOverlay(overlay, x, y, width, height)
	ui.Render()
	ui.Root().Invalidate()
	For Local py:Int = 0 Until frame.Height()
		For Local px:Int = 0 Until frame.Width()
			Local dirty:Int
			For Local i:Int = 0 Until ui.invalidCount
				If px >= ui.invalidX0[i] And px < ui.invalidX1[i] And py >= ui.invalidY0[i] And py < ui.invalidY1[i] Then dirty :+ 1
			Next
			Local exposed:Int = Not (expectTrim And overlay.Contains(px, py))
			If dirty <> exposed Then RuntimeError "Incorrect partial overlay damage"
		Next
	Next
End Function

Function CheckOverlayPainting()
	Local frame:TDisplayBuffer = TDisplayBuffer.Create(48, 32, DisplayPixelFormatRGB565)
	Local ui:TUIContext = TUIContext.CreateWithBuffer(frame)
	Local counter:TPaintCounter = New TPaintCounter
	counter.SetHeight(12)
	Local parent:TUIColumn = ui.Root().Column()
	parent.SetHeight(12)
	parent.Add(counter)
	Local outside:TPaintCounter = New TPaintCounter
	parent.Add(outside)
	ui.Render()
	Local overlay:TTestOverlay = New TTestOverlay
	overlay.SetBackgroundVisible(True)
	overlay.Style().cornerRadius = 0
	If Not ui.ShowOverlay(overlay, counter.X(), counter.Y(), counter.Width(), counter.Height()) Then RuntimeError "Overlay setup"
	ui.Layout()
	outside._SetBounds(4, parent.Y() + parent.Height() + 2, 12, 4)
	outside.calls = 0
	counter.calls = 0
	ui.InvalidateAll()
	ui.Render()
	If counter.calls Then RuntimeError "Covered widget was painted"
	If outside.calls <> 1 Then RuntimeError "Unclipped descendant was skipped"
	counter.Invalidate()
	If ui.Render() Then RuntimeError "Covered-only change scheduled a frame"
	ui.SetOverlayDamageSuppression(False)
	counter.Invalidate()
	If Not ui.Render() Then RuntimeError "Suppression switch ignored"
	ui.SetOverlayDamageSuppression(True)
	overlay.Invalidate()
	If Not ui.Render() Then RuntimeError "Overlay damage suppressed"
	outside.Invalidate()
	If Not ui.Render() Then RuntimeError "Exposed descendant damage suppressed"
	ui.InvalidateRect(counter.X(), counter.Y(), 1, 1)
	If Not ui.Render() Then RuntimeError "Explicit damage suppressed"
	overlay.Style().cornerRadius = 2
	counter.Invalidate()
	ui.Render()
	If counter.calls <> 1 Then RuntimeError "Rounded overlay suppressed underlay"
	overlay.Style().cornerRadius = 0
	overlay.SetBackgroundVisible(False)
	overlay.Style().backgroundVisible = False
	ui.InvalidateAll()
	ui.Render()
	If counter.calls <> 2 Then RuntimeError "Transparent overlay suppressed underlay"
End Function

Function CheckRotatedFocus()
	Local ui:TUIContext = TUIContext.CreateWithBuffer(TDisplayBuffer.Create(60, 60, DisplayPixelFormatRGB565))
	Local group:TUIRotatedGroup = TUIRotatedGroup.Create(20, 10)
	group.SetSize(40, 40)
	ui.Root().Add(group)
	Local row:TUIRow = group.Root().Row()
	row.SetHeight(10)
	Local a:TPaintCounter = New TPaintCounter
	Local b:TPaintCounter = New TPaintCounter
	Local outside:TPaintCounter = New TPaintCounter
	For Local child:TPaintCounter = EachIn [a,b]
		child.SetSize(10,10)
		child.clickable = True
		child.SetFocusable(True)
		row.Add(child)
	Next
	ui.Root().Add(outside)
	outside.SetSize(10,10)
	outside.SetFocusable(True)
	group.SetRotation(-900)
	group.SetPivot(0,0)
	ui.Render()
	Local x:Int = group.X() + (group.Width()-20)/2 + 4
	Local y:Int = group.Y() + (group.Height()-10)/2 - 2
	If ui.HitTest(x,y) <> a Or ui.HitTest(x,y-10) <> b Then RuntimeError "Off-center rotated hit"
	If ui.HitTest(group.X(),group.Y()) Then RuntimeError "Slot corner hit"
	If Not a.RequestFocus() Or ui.FocusedWidget() <> a Then RuntimeError "Focus host path"
	If Not ui.FocusNext() Or Not b.Focused() Then RuntimeError "Focus child order"
	If Not ui.FocusNext() Or Not outside.Focused() Or b.Focused() Then RuntimeError "Leave group focus"
	If Not ui.FocusPrevious() Or Not b.Focused() Then RuntimeError "Reverse into group"
	group.SetVisible(False)
	If ui.FocusedWidget() Or b.Focused() Or b.RequestFocus() Then RuntimeError "Hidden group focus"
End Function

Function CheckRotatedSliderDamage(angle10:Int)
	Local display:TAssembledDisplay = New TAssembledDisplay
	display.output = TDisplayBuffer.Create(39, 27, DisplayPixelFormatRGB565)
	Local full:TDisplayBuffer = TDisplayBuffer.Create(39, 27, DisplayPixelFormatRGB565)
	Local direct:TUIContext = TUIContext.CreateWithBuffer(full)
	Local strip:TUIContext = TPartialUIContext.CreatePartial(display, 3)
	Local panels:TUIRotatedGroup[] = [TUIRotatedGroup.Create(25, 9), TUIRotatedGroup.Create(25, 9)]
	Local sliders:TUISlider[2]
	For Local i:Int = 0 To 1
		Local group:TUIRotatedGroup = panels[i]
		group.SetSize(39, 27)
		group.SetPivot(7, 3)
		group.SetRotation(angle10)
		sliders[i] = group.Root().Slider(0, 100, 0)
		sliders[i].SetSize(25, 9)
		sliders[i].Style().SetPaddingEdges(0, 0, 0, 0)
	Next
	direct.Root().Add(panels[0])
	strip.Root().Add(panels[1])
	strip.Present()
	For Local value:Int = EachIn [2, 30, 43, 100, 55, 0]
		sliders[0].SetValue(value)
		sliders[1].SetValue(value)
		panels[0].Root().Context().InvalidateAll()
		direct.InvalidateAll()
		direct.Render()
		If value = 43 Then
			If strip.invalidCount <> 1 Then RuntimeError "Missing slider damage"
			Local pixels:Int = (strip.invalidX1[0]-strip.invalidX0[0]) * (strip.invalidY1[0]-strip.invalidY0[0])
			If pixels >= 25*9 Then RuntimeError "Slider movement scheduled excessive damage"
		End If
		strip.Present()
		Compare(display.output, full)
	Next
End Function

Function CheckAdaptiveWorkspace(format:Int, rotation:Int)
	Local d:TAssembledDisplay = New TAssembledDisplay
	d.output = TDisplayBuffer.Create(39,27,format)
	d.SetOrientation(rotation)
	If format = DisplayPixelFormatMono1 Then d.alignment = 8
	Local bytes:Int = DisplayMinimumStride(39,format) * Max(3,d.alignment)
	Local memory:Byte[] = New Byte[bytes+4]
	If TDisplayBuffer.CreateExternalScratch(1431655766,1,DisplayPixelFormatRGB888,Varptr memory[2],bytes) Then RuntimeError "Overflowing RGB888 pitch"
	memory[1] = 99
	memory[bytes+2] = 77
	Local renderer:TPartial2DRenderer = TPartial2DRenderer.CreateWithWorkspace(d,Varptr memory[2],bytes)
	If Not renderer Or renderer.BufferBytes() <> bytes Then RuntimeError "Adaptive capacity"
	If TPartial2DRenderer.CreateWithWorkspace(d,Varptr memory[2],DisplayMinimumStride(39,format)*d.alignment-1) Then RuntimeError "Undersized workspace"
	Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(2)
	Local w:Int = d.LogicalWidth(), h:Int = d.LogicalHeight()
	list.AddRect(0,0,w,h,$ff0000)
	list.AddRect(7,3,13,17,$007f40)
	Local full:TDisplayBuffer = TDisplayBuffer.Create(39,27,format)
	Local context:TEmbedded2DContext = TEmbedded2DContext.Create(full,d)
	list.DrawScene(context,0,0,w,h)
	For Local wide:Int = 0 To 1
		d.fullRows = wide
		d.output.Clear()
		For Local x:Int = 0 Until w Step 7
			If renderer.PresentRegion(list,x,0,Min(7,w-x),h) <= 0 Then RuntimeError "Adaptive narrow replay"
		Next
		Compare(d.output,full)
		If renderer.PresentRegion(list,0,0,w,h) <= 0 Then RuntimeError "Adaptive full replay"
		Compare(d.output,full)
	Next
	' Replay an empty scene so stale bytes cannot be hidden by opaque widgets.
	list.Clear()
	For Local background:UInt = EachIn [UInt($ffffff), UInt(0)]
		full.Clear(background)
		If renderer.PresentRegionOnColor(list,0,0,w,h,background) <= 0 Then RuntimeError "Adaptive clear"
		Compare(d.output,full)
	Next
	If memory[1] <> 99 Or memory[bytes+2] <> 77 Then RuntimeError "Adaptive workspace overrun"
End Function

Function CheckViewText(fmt:Int)
	Local actual:TDisplayBuffer = TDisplayBuffer.Create(57,45,fmt)
	Local expected:TDisplayBuffer = TDisplayBuffer.Create(57,45,fmt)
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(actual)
	Local ref:TEmbedded2DContext = TEmbedded2DContext.Create(expected)
	actual.Clear($174d71)
	expected.Clear($174d71)
	' The second view extends outside the first. Its (0,0) maps to (3,11).
	If Not g.BeginView(8,6,42,34) Or Not g.BeginView(-5,5,54,33) Then RuntimeError "Text views"
	g.SetViewport(2,3,50,30)
	ref.SetViewport(8,14,42,26)
	g.SetOrigin(-2,1)
	ref.SetOrigin(1,12)
	For Local ctx:TEmbedded2DContext = EachIn [g,ref]
		ctx.SetFont(TIconsFontAwesome6.Font())
		ctx.SetColorValue($e68941)
		If ctx.DrawText(TIconsFontAwesome6.ICON_GEAR,1,-5,2) <> 49 Then RuntimeError "Translated pen"
		ctx.SetFont(Spleen5x8Font())
		ctx.SetColorValue($ffffff)
		If ctx.DrawText("Hello",4,1,2) <> 54 Then RuntimeError "Translated label"
		If ctx.DrawTextBox("A B C",3,17,50,16,TextAlignCenter,2) <> 1 Then RuntimeError "Translated box"
	Next
	g.EndView()
	g.EndView()
	Compare(actual,expected)
End Function

Type TNavigationDisplay Extends TAssembledDisplay
	Method Width:Int() Override
		Return 157
	End Method
	Method Height:Int() Override
		Return 143
	End Method
End Type

Function BuildNavigation:TUITabView(ui:TUIContext)
	Local font:TBitmapFont = TIconsFontAwesome6.Font()
	Local tabs:TUITabView = ui.Root().TabView()
	tabs.SetGrow()
	tabs.SetTabsAtBottom(True,52)
	Local page:TUITabPage = tabs.Page("Home",font,TIconsFontAwesome6.ICON_HOUSE)
	Local tile:TUIButton = page.Button("Wi-Fi")
	tile.SetIconGlyph(font,TIconsFontAwesome6.ICON_WIFI,UIIconAbove,3,$ffd030,2)
	Local settings:TUITabPage = tabs.Page("Settings",font,TIconsFontAwesome6.ICON_GEAR,UIIconBelow)
	Local choices:TUISegmentedControl = settings.SegmentedControl()
	choices.AddItem("Off")
	choices.AddItem("On",font,TIconsFontAwesome6.ICON_BELL,UIIconBelow)
	choices.AddItem("Auto")
	choices.SetSelectedIndex(1)
	Return tabs
End Function

Function CheckNavigationReplay(adaptive:Int, fmt:Int)
	Local d:TNavigationDisplay = New TNavigationDisplay
	d.output = TDisplayBuffer.Create(d.Width(),d.Height(),fmt)
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local ref:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(d.Width(),d.Height(),fmt),Null,theme)
	Local partial:TUIContext = TPartialUIContext.CreatePartial(d,7,theme,1,adaptive)
	Local a:TUITabView = BuildNavigation(ref), b:TUITabView = BuildNavigation(partial)
	For Local phase:Int = 0 To 3
		For Local tabs:TUITabView = EachIn [a,b]
			If phase = 2 Then tabs.SetTabsAtBottom(False)
			If phase = 1 Then tabs.SetSelectedIndex(1)
			If phase = 3 Then tabs.SetSelectedIndex(0)
		Next
		ref.InvalidateAll()
		ref.Render()
		If partial.Present() <= 0 Then RuntimeError "Navigation tile replay"
		Compare(d.output,ref.frame)
	Next
End Function

Function CheckIconReplay(adaptive:Int,fmt:Int)
	Local d:TAssembledDisplay = New TAssembledDisplay
	d.output = TDisplayBuffer.Create(39,27,fmt)
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local ref:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(39,27,fmt),Null,theme)
	Local partial:TUIContext = TPartialUIContext.CreatePartial(d,3,theme,1,adaptive)
	Local a:TUIButton = ref.Root().Button("A")
	Local b:TUIButton = partial.Root().Button("A")
	For Local phase:Int = 0 To 2
		For Local button:TUIButton = EachIn [a,b]
			Select phase
				Case 0
					button.SetSize(39,27)
					If Not button.SetIconGlyph(TIconsFontAwesome6.Font(),TIconsFontAwesome6.ICON_WIFI) Then RuntimeError "Wi-Fi icon"
				Case 1
					If Not button.SetIconGlyph(TIconsFontAwesome6.Font(),TIconsFontAwesome6.ICON_BELL,True,2,$ffcc88) Then RuntimeError "Bell icon"
				Case 2
					button.SetIcon(Null)
			End Select
		Next
		ref.InvalidateAll()
		ref.Render()
		If partial.Present() <= 0 Then RuntimeError "Icon tile replay"
		Compare(d.output,ref.frame)
	Next
End Function

Function CheckSpinBoxReplay(adaptive:Int)
	Local d:TAssembledDisplay = New TAssembledDisplay
	d.output = TDisplayBuffer.Create(39,27,DisplayPixelFormatRGB565)
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local ref:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(39,27,DisplayPixelFormatRGB565),Null,theme)
	Local partial:TUIContext = TPartialUIContext.CreatePartial(d,3,theme,1,adaptive)
	Local a:TUISpinBox = TUISpinBox.Create(-99,99,-1,1,8)
	Local b:TUISpinBox = TUISpinBox.Create(-99,99,-1,1,8)
	ref.Root().Add(a)
	partial.Root().Add(b)
	For Local phase:Int = 0 To 3
		For Local box:TUISpinBox = EachIn [a,b]
			Select phase
				Case 1
					box.SetSelectedDigit(1)
				Case 2
					box._AdjustFocused(1)
				Case 3
					box.SetValue(-99)
			End Select
		Next
		ref.InvalidateAll()
		ref.Render()
		If partial.Present() <= 0 Then RuntimeError "Spinbox tile replay"
		Compare(d.output,ref.frame)
	Next
End Function

Function CheckRollerReplay(adaptive:Int)
	Local d:TAssembledDisplay = New TAssembledDisplay
	d.output = TDisplayBuffer.Create(39,27,DisplayPixelFormatRGB565)
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	Local reference:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(39,27,DisplayPixelFormatRGB565),Null,theme)
	Local partial:TUIContext = TPartialUIContext.CreatePartial(d,3,theme,1,adaptive)
	Local a:TUIRoller = TUIRoller.Create(["A","B","C","D"],9,3,True)
	Local b:TUIRoller = TUIRoller.Create(["A","B","C","D"],9,3,True)
	reference.Root().Add(a)
	partial.Root().Add(b)
	For Local phase:Int = 0 To 2
		For Local roller:TUIRoller = EachIn [a,b]
			Select phase
				Case 1
					roller._BeginPointer(10,12)
					roller._TrackPointer(10,18)
				Case 2
					roller._EndPointer()
					roller._ActivatePointer(10,18)
			End Select
		Next
		reference.InvalidateAll()
		reference.Render()
		If partial.Present() <= 0 Then RuntimeError "Roller tile replay"
		Compare(d.output,reference.frame)
	Next
End Function

Function CheckUIWorkspace()
	Local d:TAssembledDisplay = New TAssembledDisplay
	d.output = TDisplayBuffer.Create(39,27,DisplayPixelFormatRGB565)
	Local memory:Byte[] = New Byte[39*2*3]
	Local ui:TUIContext = TPartialUIContext.CreateWithWorkspace(d,Varptr memory[0],memory.Length)
	If Not ui Or ui.Present() <= 0 Then RuntimeError "External adaptive UI setup"
	d.writes = 0
	ui.InvalidateRect(7,3,5,20)
	If ui.Present() <= 0 Or d.writes <> 1 Then RuntimeError "Narrow UI damage did not use a taller tile"
	If TPartialUIContext.CreateWithWorkspace(d,Varptr memory[0],77) Then RuntimeError "UI accepted undersized workspace"
End Function

Function CheckGradientPixels()
	Local style:TUIStyle = New TUIStyle
	style.background = $ff0000
	style.gradientEnd = $0000ff
	For Local axis:Int = 1 To 2
		style.gradientAxis = axis
		Local copy:TUIStyle = style.Copy()
		If copy.gradientAxis <> axis Or copy.gradientEnd <> style.gradientEnd Then RuntimeError "Gradient style copy"
		For Local fmt:Int = EachIn [DisplayPixelFormatRGB888,DisplayPixelFormatRGB565,DisplayPixelFormatRGB565BE,DisplayPixelFormatMono1]
			Local raster:TDisplayBuffer = TDisplayBuffer.Create(29,31,fmt)
			Local ref:TDisplayBuffer = TDisplayBuffer.Create(29,31,fmt)
			Local g:TEmbedded2DContext = TEmbedded2DContext.Create(raster)
			Local oracle:TEmbedded2DContext = TEmbedded2DContext.Create(ref)
			For Local angle:Int = -90 To 270 Step 90
				For Local ctx:TEmbedded2DContext = EachIn [g,oracle]
					If angle >= 0 Then ctx.BeginView(1,2,25,26,angle)
					ctx.SetOrigin(2,1)
					If angle >= 0 Then ctx.SetViewport(5,3,12,14)
				Next
				For Local w:Int = 1 To 15
					Local h:Int = 16-w
					For Local rad:Int = 0 To Min(w,h)/2+1
						Local mask:TDisplayBuffer = TDisplayBuffer.Create(w,h,DisplayPixelFormatMono1)
						Local m:TEmbedded2DContext = TEmbedded2DContext.Create(mask)
						m.SetColorValue($ffffff)
						m.FillRoundRect(0,0,w,h,rad)
						raster.Clear(); ref.Clear()
						g.SetColorValue($004000)
						g.FillRoundRectGradient(1,1,w,h,rad,style.background,style.gradientEnd,axis)
						g.Plot(16,16)
						oracle.SetColorValue($004000)
						oracle.Plot(16,16)
						For Local y:Int = 0 Until h
							For Local x:Int = 0 Until w
								If Not mask.Pixel(x,y) Then Continue
								Local span:Int = w-1, pos:Int = x
								If axis = GraphicsGradientVertical Then
									span = h-1; pos = y
								End If
								Local red:Int = 255, blue:Int
								If span Then
									red = (255*(span-pos)+span/2)/span
									blue = (255*pos+span/2)/span
								End If
								oracle.SetColor(red,0,blue)
								oracle.Plot(1+x,1+y)
							Next
						Next
						Compare(raster,ref)
					Next
				Next
				If angle >= 0 Then
					g.EndView(); oracle.EndView()
				End If
			Next
		Next
	Next
End Function

Function CheckGradientControlDamage()
	Local actual:TDisplayBuffer = TDisplayBuffer.Create(180,70,DisplayPixelFormatRGB565)
	Local reference:TDisplayBuffer = TDisplayBuffer.Create(180,70,DisplayPixelFormatRGB565)
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	theme.progressFill.gradientAxis = GraphicsGradientHorizontal
	theme.progressFill.gradientEnd = $f98148
	theme.controlActive.gradientAxis = GraphicsGradientHorizontal
	theme.controlActive.gradientEnd = $a8f348
	Local a:TUIContext = TUIContext.CreateWithBuffer(actual,Null,theme)
	Local b:TUIContext = TUIContext.CreateWithBuffer(reference,Null,theme)
	Local sliders:TUISlider[2], bars:TUIProgressBar[2]
	Local i:Int
	For Local ui:TUIContext = EachIn [a,b]
		sliders[i] = ui.Root().Slider(0,100,0)
		sliders[i].SetSize(153,23)
		sliders[i].Style().gradientAxis = GraphicsGradientHorizontal
		sliders[i].Style().gradientEnd = $445ca0
		bars[i] = ui.Root().ProgressBar(0,100,0)
		bars[i].SetSize(147,21)
		i :+ 1
	Next
	For Local enabled:Int = 0 To 1
		For Local slider:TUISlider = EachIn sliders
			slider.SetEnabled(enabled)
		Next
		For Local value:Int = EachIn [80,2,100,51,0]
			For Local j:Int = 0 Until 2
				sliders[j].SetValue(value)
				bars[j].SetValue(value)
			Next
			a.Render()
			b.InvalidateAll()
			b.Render()
			Compare(actual,reference)
		Next
	Next
End Function

Function CheckGaugeValueText()
	Local actual:TDisplayBuffer = TDisplayBuffer.Create(160,100,DisplayPixelFormatRGB565)
	Local reference:TDisplayBuffer = TDisplayBuffer.Create(160,100,DisplayPixelFormatRGB565)
	Local ui:TUIContext = TUIContext.CreateWithBuffer(actual)
	Local expected:TEmbedded2DContext = TEmbedded2DContext.Create(reference)
	Local gauge:TUIArcGauge = ui.Root().ArcGauge(-2147483647-1,2147483647,0)
	gauge.SetSize(140,90)
	Local style:TUIStyle = gauge.Style()
	style.font = Spleen5x8Font()
	style.fontScale = 2
	ui.Layout()
	Local radius:Int, cx:Int, cy:Int
	gauge._ArcBounds(style,radius,cx,cy)
	For Local unit:String = EachIn ["%","~r~nlong second line~n3",""," kg"]
		gauge.SetUnit(unit)
		For Local value:Int = EachIn [-2147483647-1,-108,0,7,2147483647]
			gauge.SetValue(value)
			actual.Clear()
			reference.Clear()
			gauge.SetShowValue(True)
			gauge.Draw(ui.Graphics())
			gauge.SetShowValue(False)
			gauge.Draw(expected)
			Local text:String = String(value) + unit
			expected.SetFont(style.font)
			expected.SetColorValue(style.foreground)
			expected.DrawText(text,cx-style.font.TextWidth(text,2)/2,cy-style.font.LineHeight(),2)
			Compare(actual,reference)
		Next
	Next
End Function

Function CheckGaugeTickCache()
	Local a:TDisplayBuffer = TDisplayBuffer.Create(100,100,DisplayPixelFormatRGB565)
	Local b:TDisplayBuffer = TDisplayBuffer.Create(100,100,DisplayPixelFormatRGB565)
	Local plain:TUIContext = TUIContext.CreateWithBuffer(a)
	Local cached:TUIContext = TUIContext.CreateWithBuffer(b)
	Local g:TUIArcGauge = plain.Root().ArcGauge(0,100,31)
	Local h:TUIArcGauge = cached.Root().ArcGauge(0,100,31)
	For Local budget:Int = EachIn [176,32,0]
		h.SetTickCacheBudget(budget)
		For Local pass:Int = 0 To 4
			For Local gauge:TUIArcGauge = EachIn [g,h]
				gauge.SetSize(70-pass*2,80-pass)
				gauge.SetTickCount(10-pass)
				gauge.SetArcWidth(3+pass)
			Next
			plain.InvalidateAll()
			cached.InvalidateAll()
			plain.Render()
			cached.Render()
			Compare(a,b)
			g.SetValue(41+pass)
			h.SetValue(41+pass)
			plain.Render()
			cached.Render()
			Compare(a,b)
		Next
	Next
End Function

Function CheckGroupFade()
	Local group:TUIRotatedGroup = TUIRotatedGroup.Create(2,2)
	group.SetOpacity(0)
	Local start:UInt = $ffffff80
	group.FadeTo(255,1000,start)
	group.FadeTo(0,1000,start + 500:UInt)
	If group.Opacity() <> 128 Then RuntimeError "Fade turnaround"
	If Not group.AdvanceFade(start + 750:UInt) Or group.Opacity() <> 64 Then RuntimeError "Fade reversal speed"
	If group.AdvanceFade(start + 1010:UInt) Or group.Opacity() <> 0 Then RuntimeError "Late fade endpoint"
	group.FadeTo(300,0,start)
	If group.Opacity() <> 255 Then RuntimeError "Immediate fade"
	group.FadeTo(0,1000,start)
	group.SetOpacity(220)
	If group.AdvanceFade(start + 500:UInt) Or group.Opacity() <> 220 Then RuntimeError "Manual fade cancellation"
End Function

Function CheckWidgetRotation()
	Local display:TAssembledDisplay = New TAssembledDisplay
	display.output = TDisplayBuffer.Create(39, 27, DisplayPixelFormatRGB565)
	Local full:TDisplayBuffer = TDisplayBuffer.Create(39, 27, DisplayPixelFormatRGB565)
	Local direct:TUIContext = TUIContext.CreateWithBuffer(full)
	Local strip:TUIContext = TPartialUIContext.CreatePartial(display, 3)
	Local a:TUIRotatedGroup = TUIRotatedGroup.Create(11, 7)
	Local b:TUIRotatedGroup = TUIRotatedGroup.CreateBounded(11, 7, 154)
	If Not b Then RuntimeError "Exact group budget rejected"
	a.SetSize(21, 17)
	b.SetSize(21, 17)
	direct.Root().Add(a)
	strip.Root().Add(b)
	Local ca:TPaintCounter = New TPaintCounter
	Local cb:TPaintCounter = New TPaintCounter
	ca.SetSize(4, 2)
	cb.SetSize(4, 2)
	a.Root().Column().Add(ca)
	b.Root().Column().Add(cb)
	For Local angle:Int = EachIn [0, 900, 375, -1230]
		a.SetRotation(angle)
		b.SetRotation(angle)
		direct.Render()
		strip.Present()
		Compare(display.output, full)
		If ca.calls <> 1 Or cb.calls <> 1 Then RuntimeError "Source repainted on strip or angle change"
		Local cx:Int = a.X() + (a.Width()-11)/2 + 5
		Local cy:Int = a.Y() + (a.Height()-7)/2 + 3
		If angle = 0 And full.Pixel(cx-5, cy-3) <> $ff0000 Then RuntimeError "Missing unrotated child"
		If angle = 900 And full.Pixel(cx+3, cy-5) <> $ff0000 Then RuntimeError "Incorrect clockwise pivot"
	Next
	If TUIRotatedGroup.CreateBounded(11,7,153) Or a.RasterBytes() <> 154 Then RuntimeError "Group budget"
	a.SetRotation(0)
	b.SetRotation(0)
	Local px:Int = a.X() + (a.Width()-11)/2
	Local py:Int = a.Y() + (a.Height()-7)/2
	Local background:UInt
	Local expected:TDisplayBuffer = TDisplayBuffer.Create(1,1,DisplayPixelFormatRGB565)
	For Local alpha:Int = EachIn [0, 64, 128, 192, 255]
		a.SetOpacity(alpha)
		b.SetOpacity(alpha)
		direct.Render()
		strip.Present()
		Compare(display.output, full)
		If alpha = 0 Then background = full.Pixel(px,py)
		Local red:Int = (255*alpha + Int(background Shr 16)*(255-alpha) + 127)/255
		Local green:Int = (Int((background Shr 8) & 255)*(255-alpha) + 127)/255
		Local blue:Int = (Int(background & 255)*(255-alpha) + 127)/255
		expected.SetPixel(0,0,UInt((red Shl 16) | (green Shl 8) | blue))
		If full.Pixel(px,py) <> expected.Pixel(0,0) Then RuntimeError "Group blend against backdrop"
	Next

	a.SetPivot(1, 2)
	b.SetPivot(1, 2)
	ca.SetVisible(False)
	cb.SetVisible(False)
	If Not direct.Render() Then RuntimeError "Missing rotation invalidation"
	strip.Present()
	Compare(display.output, full)
	ca.SetVisible(True)
	cb.SetVisible(True)
	If Not direct.Render() Then RuntimeError "Child change lost"
	strip.Present()
	Compare(display.output, full)
	If ca.calls <> 2 Or cb.calls <> 2 Then RuntimeError "Child cache invalidation"
End Function

Function CheckPackedWireLayout()
	Local strip:TDisplayBuffer = TDisplayBuffer.Create(8, 3, DisplayPixelFormatRGB565BE)
	Local pixels:Byte Ptr = strip.Pixels()
	If Not strip.SetPackedLayout(5, 3) Or strip.Stride() <> 10 Or strip.Size() <> 30 Then RuntimeError "Packed pitch"
	If strip.SetPackedLayout(9, 3) Or strip.SetPackedLayout(0, 1) Then RuntimeError "Invalid packed dimensions"
	If strip.Pixels() <> pixels Or strip.Stride() <> 10 Then RuntimeError "Packed storage changed"
	strip.SetPixel(4, 2, $ff0000)
	If pixels[28] <> $f8 Or pixels[29] <> 0 Or strip.Pixel(4, 2) <> $ff0000 Then RuntimeError "Wire pixel"
	If Not strip.SetPackedLayout(8, 3) Or strip.Size() <> 48 Then RuntimeError "Full pitch restore"
	Local external:TDisplayBuffer = TDisplayBuffer.CreateExternal(5, 3, DisplayPixelFormatRGB565BE, pixels + 1, 11)
	If external.SetPackedLayout(1, 1) Then RuntimeError "External storage layout changed"
	external.Clear($00ff00)
	If pixels[1] <> $07 Or pixels[2] <> $e0 Or external.Pixel(4, 2) <> $00ff00 Then RuntimeError "Unaligned raster"
End Function

For Local destFormat:Int = EachIn [DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE]
	CheckNativeRotation(DisplayPixelFormatRGB565, destFormat)
	CheckNativeRotation(DisplayPixelFormatRGB888, destFormat)
Next
CheckOverlayTrim(12, 0, 11, 17, -1, True)
CheckOverlayTrim(0, 0, 23, 7, -1, True)
CheckOverlayTrim(6, 0, 9, 17, -1, True)
CheckOverlayTrim(0, 6, 23, 7, -1, True)
CheckOverlayTrim(0, 0, 9, 7, 0, True)
CheckOverlayTrim(4, 3, 9, 7, 0, True)
CheckOverlayTrim(4, 3, 9, 7, -1, False)
CheckRotatedFocus()
For Local angle10:Int = EachIn [0, 370, 900, -1230]
	CheckRotatedSliderDamage(angle10)
Next
For Local format:Int = EachIn [DisplayPixelFormatRGB565,DisplayPixelFormatRGB565BE,DisplayPixelFormatMono1,DisplayPixelFormatRGB888]
	CheckViewText(format)
Next
For Local mode:Int = 0 To 1
	CheckNavigationReplay(mode,DisplayPixelFormatRGB565)
	CheckNavigationReplay(mode,DisplayPixelFormatMono1)
	CheckIconReplay(mode,DisplayPixelFormatRGB565)
	CheckIconReplay(mode,DisplayPixelFormatMono1)
Next
CheckSpinBoxReplay(False)
CheckSpinBoxReplay(True)
CheckRollerReplay(False)
CheckRollerReplay(True)
CheckUIWorkspace()
CheckGradientPixels()
CheckGradientControlDamage()
CheckGaugeValueText()
CheckGaugeTickCache()
CheckGroupFade()
CheckWidgetRotation()
CheckOverlayPainting()
CheckRotationPositions()
CheckPackedWireLayout()
For Local orientation:Int = 0 To 270 Step 90
	CheckAdaptiveWorkspace(DisplayPixelFormatMono1,orientation)
	CheckAdaptiveWorkspace(DisplayPixelFormatRGB565,orientation)
	CheckAdaptiveWorkspace(DisplayPixelFormatRGB565BE,orientation)
	For Local buffers:Int = 1 To 2
		Exercise(DisplayPixelFormatMono1, orientation, buffers)
		Exercise(DisplayPixelFormatRGB565, orientation, buffers)
		Exercise(DisplayPixelFormatRGB565BE, orientation, buffers)
	Next
Next
Print "Partial rendering equivalence: PASS"
