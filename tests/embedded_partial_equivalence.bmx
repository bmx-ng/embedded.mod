SuperStrict
Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.UI.Partial
Import Embedded.Graphics2D.Commands

Type TTestOverlay Extends TUIColumn
End Type

Type TAssembledDisplay Extends TDisplay
	Field output:TDisplayBuffer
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
	Local list:TEmbeddedDrawList = TEmbeddedDrawList.Create(3)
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
	display.writes = 0
	Local partial:TUIContext = TPartialUIContext.CreatePartial(display, rows, Null, buffers)
	Local reference:TUIContext = TUIContext.CreateWithBuffer(full, display)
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
	overlay.Label("A")
	other.Label("A")
	partial.ShowOverlay(overlay, 4, 4, 18, 15)
	reference.ShowOverlay(other, 4, 4, 18, 15)
	partial.Toast("Hi", 60000)
	reference.Toast("Hi", 60000)
	If partial.Present() <= 0 Then RuntimeError "Overlay presentation failed"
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

CheckPackedWireLayout()
For Local orientation:Int = 0 To 270 Step 90
	For Local buffers:Int = 1 To 2
		Exercise(DisplayPixelFormatMono1, orientation, buffers)
		Exercise(DisplayPixelFormatRGB565, orientation, buffers)
		Exercise(DisplayPixelFormatRGB565BE, orientation, buffers)
	Next
Next
Print "Partial rendering equivalence: PASS"
