SuperStrict
Framework BRL.StandardIO
Import Embedded.UI.Partial

Type TAssembledDisplay Extends TDisplay
	Field output:TDisplayBuffer
	Field writes:Int
	Field failAt:Int
	Field pending:TDisplayBuffer
	Field dx:Int, dy:Int, dw:Int, dh:Int

	Method Width:Int()
		Return 39
	End Method
	Method Height:Int()
		Return 27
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
		writes :+ 1
		If writes = failAt Then Return DisplayErrorGeneric
		Local source:TDisplayBuffer = TDisplayBuffer.CreateExternal(width, height, format, pixels, stride)
		For Local row:Int = 0 Until height
			For Local col:Int = 0 Until width
				output.SetPixel(x + col, y + row, source.Pixel(col, row))
			Next
		Next
		Return True
	End Method
End Type

Function Compare(actual:TDisplayBuffer, expected:TDisplayBuffer)
	For Local y:Int = 0 Until actual.Height()
		For Local x:Int = 0 Until actual.Width()
			If actual.Pixel(x, y) <> expected.Pixel(x, y) Then RuntimeError "Pixel mismatch at " + x + "," + y
		Next
	Next
End Function

Type TPartialScene Implements IEmbedded2DScene
	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		g.SetClsColorValue($305080)
		g.Cls()
		g.SetColorValue($ff8000)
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
	Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(display, 5, buffers)
	If renderer.BufferBytes() <> DisplayMinimumStride(39, format) * 5 * buffers Then RuntimeError "Strip size"
	Local scene:TPartialScene = New TPartialScene
	Local full:TDisplayBuffer = display.CreateBuffer()
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(full, display)
	scene.DrawScene(g, 0, 0, g.Width(), g.Height())
	If renderer.PresentRegion(scene, 0, 0, g.Width(), g.Height()) <= 0 Then RuntimeError "Replay failed"
	Compare(display.output, full)
	display.writes = 0
	Local partial:TUIContext = TPartialUIContext.CreatePartial(display, 5, Null, buffers)
	Local reference:TUIContext = TUIContext.CreateWithBuffer(display.CreateBuffer(), display)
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
End Function

For Local orientation:Int = 0 To 270 Step 90
	For Local buffers:Int = 1 To 2
		Exercise(DisplayPixelFormatMono1, orientation, buffers)
		Exercise(DisplayPixelFormatRGB565, orientation, buffers)
	Next
Next
Print "Partial rendering equivalence: PASS"
