SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D.Commands
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
?embedded
Import Embedded.System.Time
Import Embedded.Runtime.Memory
?Not embedded
Extern "C"
	Function HostAllocated:Size_T() = "GC_get_total_bytes"
End Extern
?

Function Check(ok:Int, message:String)
	If Not ok Then RuntimeError message
End Function

' Same geometry and painter order for the immediate oracle and the recorder.
Type TGauge Implements IEmbedded2DScene, IEmbedded2DClippedScene
	Field list:TEmbeddedDrawList
	Field font:TBitmapFont

	Method Line(g:TEmbedded2DContext, x:Int, y:Int, ex:Int, ey:Int)
		If list Then
			Check(list.AddLine(g, x, y, ex, ey), "Line capacity")
		Else
			g.DrawLine(x, y, ex, ey)
		End If
	End Method

	Method Arc(g:TEmbedded2DContext, sweep:Int)
		If list Then
			Check(list.AddArc(g, 28, 31, 26, 145, sweep, 3), "Arc capacity")
		Else
			g.DrawArc(28, 31, 26, 145, sweep, 3)
		End If
	End Method

	Method Label(g:TEmbedded2DContext, value:String, x:Int, y:Int, scale:Int)
		If list Then
			Check(list.AddText(g, value, x, y, scale), "Text capacity")
		Else
			g.DrawText(value, x, y, scale)
		End If
	End Method

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		g.SetOrigin(0, 0)
		If list Then
			Check(list.AddRect(0, 0, g.Width(), g.Height(), $172437), "Background capacity")
		Else
			g.SetColorValue($172437)
			g.FillRect(0, 0, g.Width(), g.Height())
		End If
		Check(g.BeginView(5, 4, 68, 66), "Gauge view")
		g.SetViewport(2, 2, 61, 59)
		g.SetOrigin(3, 1)
		g.SetColorValue($495d78)
		Arc(g, 250)
		g.SetColorValue($20d090)
		Arc(g, 178)
		g.SetColorValue($ffffff)
		Line(g, 4, 39, 8, 37)
		Line(g, 28, 4, 28, 9)
		Line(g, 49, 13, 45, 16)
		Line(g, 28, 31, 47, 12)
		g.SetFont(font)
		Label(g, "72", 20, 31, 2)
		Check(g.BeginView(38, 34, 15, 20, 90), "Unit view")
		g.SetViewport(1, 0, 15, 11)
		g.SetColorValue($b0d0ff)
		Label(g, "kPa", -1, 1, 1)
		Check(g.EndView(), "Unit restore")
		' Cross the parent clip and paint over earlier commands.
		g.SetColorValue($e08000)
		Line(g, -8, 58, 65, 46)
		Check(g.EndView(), "Gauge restore")
	End Method
End Type

Type TGaugeDisplay Extends TDisplay
	Field frame:TDisplayBuffer
	Method Width:Int()
		Return frame.Width()
	End Method
	Method Height:Int()
		Return frame.Height()
	End Method
	Method PreferredPixelFormat:Int()
		Return frame.Format()
	End Method
	Method Capabilities:Int()
		Return DisplayCapabilityLocalPresent
	End Method
	Method SetEnabled:Int(enabled:Int)
		Return True
	End Method
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, w:Int, h:Int)
		RuntimeError "Unexpected full presentation"
	End Method
	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, w:Int, h:Int)
		For Local row:Int = 0 Until h
			MemCopy(frame.Pixels() + (y + row) * frame.Stride() + x * 2, pixels + row * stride, Size_T(w * 2))
		Next
		Return True
	End Method
End Type

Function CheckFrame(expected:TDisplayBuffer, actual:TDisplayBuffer)
	For Local y:Int = 0 Until expected.Height()
		For Local x:Int = 0 Until expected.Width()
			If expected.Pixel(x, y) <> actual.Pixel(x, y) Then RuntimeError "Gauge pixel mismatch at " + x + "," + y
		Next
	Next
End Function

Function Tick:ULong()
?embedded
	Return MonotonicMicroseconds()
?Not embedded
	Return ULong(MilliSecs()) * 1000
?
End Function

Function Allocated:ULong()
?embedded
	Return ArenaUsed()
?Not embedded
	Return HostAllocated()
?
End Function

Function Measure(scene:IEmbedded2DScene, g:TEmbedded2DContext, strips:TPartial2DRenderer, mode:String)
	?embedded
	Const rounds:Int = 200
?Not embedded
	Const rounds:Int = 4000
?
	For Local strip:Int = 0 To 1
		Local start:ULong = Tick()
?embedded
		Local allocs:UInt = ArenaAllocationCount()
?Not embedded
		Local allocatedBefore:Size_T = HostAllocated()
?
		For Local i:Int = 0 Until rounds
			If strip Then
				Check(strips.PresentRegion(scene, 0, 0, g.Width(), g.Height()) > 0, "Timed strip")
			Else
				scene.DrawScene(g, 0, 0, g.Width(), g.Height())
			End If
		Next
		Local elapsed:ULong = Tick() - start
?embedded
		Check(ArenaAllocationCount() = allocs, "Timed replay allocated")
?Not embedded
		Check(HostAllocated() = allocatedBefore, "Timed replay allocated")
?
		Print "GAUGE,mode=" + mode + ",strip=" + strip + ",frames=" + rounds + ",elapsed_us=" + elapsed
	Next
End Function

Function Exercise(angle:Int, smooth:Int = False)
	Local d:TGaugeDisplay = New TGaugeDisplay
	d.frame = TDisplayBuffer.Create(97, 79, DisplayPixelFormatRGB565)
	d.SetOrientation(angle)
	Local expected:TDisplayBuffer = TDisplayBuffer.Create(97, 79, DisplayPixelFormatRGB565)
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(expected, d)
	Local dest:TEmbedded2DContext = TEmbedded2DContext.Create(d.frame, d)
	g.SetDirtyTracking(False)
	dest.SetDirtyTracking(False)
	Local gauge:TGauge = New TGauge
	g.SetAntialiasing(smooth)
	gauge.font = Spleen5x8Font()
	gauge.DrawScene(g, 0, 0, g.Width(), g.Height())
	Local before:ULong = Allocated()
	Local commands:TEmbeddedDrawList = TEmbeddedDrawList.Create(10)
	Local storage:ULong = Allocated() - before
	gauge.list = commands
	gauge.DrawScene(g, 0, 0, g.Width(), g.Height())
	Check(commands.Count() = 10 And Not commands.AddLine(g, 0, 0, 1, 1), "Bounded commands")
	gauge.list = Null
?embedded
	CollectObjects()
?Not embedded
	GCCollect()
?
	g.SetOrigin(21, 15)
	g.SetColorValue(0)
	g.SetFont(Null)
	g.SetViewport(0, 0, 1, 1)
	commands.DrawScene(dest, 0, 0, dest.Width(), dest.Height())
	CheckFrame(expected, d.frame)
	Local strips:TPartial2DRenderer = TPartial2DRenderer.Create(d, 7)
	d.frame.Clear($ff00ff)
	Check(strips.PresentRegion(commands, 0, 0, dest.Width(), dest.Height()) > 0, "Whole strip replay")
	CheckFrame(expected, d.frame)
	dest.SetColorValue($ff00ff)
	dest.FillRect(12, 13, 45, 37)
	Check(strips.PresentRegion(commands, 12, 13, 45, 37) > 0, "Damaged strip replay")
	CheckFrame(expected, d.frame)
	If angle = 0 And Not smooth Then
		Print "GAUGE,slots=" + commands.Count() + ",storage_bytes=" + storage
		Measure(gauge, dest, strips, "immediate")
		Measure(commands, dest, strips, "retained")
	End If
	commands.Clear()
	Check(commands.Count() = 0 And commands.AddRect(0, 0, 1, 1, 0), "Cleared slots")
End Function

?embedded
Delay 3000
?
For Local angle:Int = 0 To 270 Step 90
?embedded
	CollectObjects()
?
	Exercise(angle)
	Exercise(angle,True)
Next
Print "Retained gauge: PASS"
