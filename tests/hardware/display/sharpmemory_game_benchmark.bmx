SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D.Commands
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.System.Time
Import Embedded.Runtime.Memory
Import "sharpmemory_p4_nano_setup.bmx"

' Time the real local presentation and optionally assemble submitted rows for verification.
Type TRowSink Extends TDisplay
	Field panel:TSharpMemoryDisplay
	Field elapsed:ULong
	Field bytes:Int
	Field mirror:TDisplayBuffer
	Method Width:Int()
		Return 400
	End Method
	Method Height:Int()
		Return 240
	End Method
	Method PreferredPixelFormat:Int()
		Return DisplayPixelFormatMono1
	End Method
	Method Capabilities:Int()
		Return panel.Capabilities()
	End Method
	Method LocalRequiresFullRows:Int() Override
		Return panel.LocalRequiresFullRows()
	End Method
	Method SetEnabled:Int(enabled:Int)
		Return False
	End Method
	Method PresentPixels:Int(p:Byte Ptr, stride:Int, fmt:Int, x:Int, y:Int, w:Int, h:Int)
		Return DisplayErrorUnsupportedOperation
	End Method
	Method PresentLocalPixels:Int(p:Byte Ptr, stride:Int, fmt:Int, x:Int, y:Int, w:Int, h:Int)
		If x Or w <> 400 Or fmt <> DisplayPixelFormatMono1 Then Return DisplayErrorInvalidArgument
		Local t:ULong = MonotonicMicroseconds()
		Local ok:Int = panel.PresentLocalPixels(p, stride, fmt, x, y, w, h)
		elapsed :+ MonotonicMicroseconds() - t
		bytes :+ 2 + h * 52
		If mirror Then
			For Local i:Int = 0 Until h
				MemCopy(mirror.Pixels() + (y + i) * 50, p + i * stride, 50)
			Next
		End If
		Return ok
	End Method
End Type

Type TPlayfield Implements IEmbedded2DScene
	Field background:TEmbeddedDrawList
	Field phase:Int
	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, w:Int, h:Int)
		background.DrawScene(g, x, y, w, h)
		Local shift:Int = phase Mod 80
		Local sy:Int = 100 + (phase Mod 16)
		g.SetColorValue(0)
		For Local player:Int = 0 Until 2
			Local sx:Int = 20 + shift + player * 200
			g.FillRect(sx + 5, sy, 6, 3)
			g.FillRect(sx + 2, sy + 3, 12, 6)
			g.FillRect(sx, sy + 9, 16, 2)
			g.FillRect(sx + 2, sy + 11, 2, 1)
			g.FillRect(sx + 12, sy + 11, 2, 1)
		Next
	End Method
End Type

Function Require(ok:Int)
	If ok <= 0 Then RuntimeError "Sharp benchmark operation failed"
End Function

Function Redraw(scene:TPlayfield, g:TEmbedded2DContext, x:Int, y:Int, w:Int, h:Int)
	g.SetViewport(x, y, w, h)
	scene.DrawScene(g, x, y, w, h)
	g.ResetViewport()
End Function

' Modes: full screen, two separate narrow boxes, one shared row band, strip replay, batched boxes.
Function Trial(panel:TSharpMemoryDisplay, scene:TPlayfield, sink:TRowSink, strips:TPartial2DRenderer, ..
		g:TEmbedded2DContext, reference:TEmbedded2DContext, mode:Int, verify:Int)
	Const frames:Int = 32
	Local total:ULong, tx:ULong
	Local bytes:Int
	Local frame:TDisplayBuffer = g.RenderTarget()
	scene.phase = 0
	Redraw(scene, g, 0, 0, 400, 240)
	Require(panel.Present(frame))
	sink.elapsed = 0
	sink.bytes = 0
	If verify Then sink.mirror = frame
	Local xs:Int[2], ys:Int[2], widths:Int[2], heights:Int[2]
	Local allocs:UInt = ArenaAllocationCount()
	For Local i:Int = 1 To frames
		Local start:ULong = MonotonicMicroseconds()
		scene.phase = i
		Local y:Int = 100 + Min((i - 1) Mod 16, i Mod 16)
		Local h:Int = 12 + Abs(i Mod 16 - (i - 1) Mod 16)
		Local x:Int = 20 + i - 1
		If mode = 3 Then
			Require(strips.PresentRegion(scene, x, y, 217, h))
		Else
			Select mode
				Case 0
					Redraw(scene, g, 0, 0, 400, 240)
				Case 1, 4
					Redraw(scene, g, x, y, 17, h)
					Redraw(scene, g, x + 200, y, 17, h)
				Case 2
					Redraw(scene, g, 0, y, 400, h)
			End Select
			Local before:ULong = MonotonicMicroseconds()
			Select mode
				Case 0
					Require(panel.Present(frame))
					bytes :+ 12482
				Case 1
					Require(panel.PresentRegion(frame, x, y, 17, h))
					Require(panel.PresentRegion(frame, x + 200, y, 17, h))
					bytes :+ 2 * (2 + h * 52)
				Case 4
					xs[0] = x
					xs[1] = x + 200
					For Local n:Int = 0 Until 2
						ys[n] = y
						widths[n] = 17
						heights[n] = h
					Next
					Require(panel.PresentRegions(frame, Varptr xs[0], Varptr ys[0], Varptr widths[0], Varptr heights[0], 2))
					bytes :+ 2 + h * 52
				Case 2
					Require(panel.PresentRegion(frame, 0, y, 400, h))
					bytes :+ 2 + h * 52
			End Select
			tx :+ MonotonicMicroseconds() - before
		End If
		total :+ MonotonicMicroseconds() - start
		If verify Then
			Redraw(scene, reference, 0, 0, 400, 240)
			Local expected:TDisplayBuffer = reference.RenderTarget()
			For Local j:Int = 0 Until frame.Size()
				If frame.Pixels()[j] <> expected.Pixels()[j] Then RuntimeError "Frame mismatch"
			Next
		End If
		Delay(0)
	Next
	sink.mirror = Null
	If mode = 3 Then
		tx = sink.elapsed
		bytes = sink.bytes
	End If
	Local allocations:UInt = ArenaAllocationCount() - allocs
	Print "SHARP,mode=" + mode + ",verify=" + verify + ",hz=" + SPIGetBaudrate(Controller) + ",frames=" + frames + ..
		",total_us=" + total + ",present_us=" + tx + ",wire_bytes=" + bytes + ",allocations=" + allocations
End Function

Local panel:TSharpMemoryDisplay = OpenSharpMemoryPanel()
Local g:TEmbedded2DContext = TEmbedded2DContext.Create(RenderTarget(), panel)
g.SetDirtyTracking(False)
Local scene:TPlayfield = New TPlayfield
scene.background = TEmbeddedDrawList.Create(52)
Require(scene.background.AddRect(0, 0, 400, 240, $ffffff))
For Local i:Int = 0 Until 48
	Require(scene.background.AddRect((i * 71) Mod 400, (i * 47) Mod 240, 2, 2, 0))
Next
g.SetFont(Spleen5x8Font())
g.SetColorValue(0)
Require(scene.background.AddText(g, "SHARP  /  STAR PATROL", 12, 10))
Local sink:TRowSink = New TRowSink
sink.panel = panel
Local strips:TPartial2DRenderer = TPartial2DRenderer.Create(sink, 12)
Local reference:TEmbedded2DContext = TEmbedded2DContext.Create(panel.CreateBuffer())
reference.SetDirtyTracking(False)
For Local rate:Int = 1 To 2
	Require(SPISetBaudrate(Controller, UInt(rate * 1000000)) > 0)
	For Local mode:Int = 0 To 4
		If rate = 1 Then Trial(panel, scene, sink, strips, g, reference, mode, True)
		Trial(panel, scene, sink, strips, g, reference, mode, False)
	Next
Next
Print "SHARP,done"
' Leave a visible, paced animation and keep servicing serial VCOM.
Local phase:Int
While True
	Local oldY:Int = 100 + phase Mod 16
	phase = (phase + 1) Mod 80
	scene.phase = phase
	Local newY:Int = 100 + phase Mod 16
	Require(strips.PresentRegion(scene, 0, Min(oldY,newY), 400, 12 + Abs(newY-oldY)))
	Require(panel.ServiceVCOM())
	Delay(16)
Wend
