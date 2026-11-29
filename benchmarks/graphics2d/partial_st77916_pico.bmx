SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D.Partial
Import Embedded.Drivers.Displays.ST77916
Import Embedded.Hardware.QSPI
Import Embedded.System.Time
Import Embedded.Runtime.Memory

Type TStripScene Implements IEmbedded2DScene
	Field rasterTime:ULong
	Field phase:Int

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		Local start:ULong = MonotonicMicroseconds()
		g.SetClsColorValue($203040)
		g.Cls()
		g.SetColorValue($4080e0)
		g.FillRoundRect(24, 50, 312, 240, 18)
		g.SetColorValue($ffffff)
		g.FillCircle(110 + phase * 3, 168, 33)
		rasterTime :+ MonotonicMicroseconds() - start
	End Method
End Type

Function Measure(display:TDisplay, divisor:Int, buffers:Int)
	Local scene:TStripScene = New TStripScene
	Local g:TEmbedded2DContext
	Local frame:TDisplayBuffer
	Local renderer:TPartial2DRenderer
	Local drawBytes:Int
	If divisor = 1 Then
		frame = display.CreateBuffer()
		If Not frame Then RuntimeError "Full buffer allocation failed"
		g = TEmbedded2DContext.Create(frame, display)
		drawBytes = frame.Size()
	Else
		renderer = TPartial2DRenderer.Create(display, display.Height() / divisor, buffers)
		If Not renderer Then RuntimeError "Strip configuration unavailable"
		drawBytes = renderer.BufferBytes()
	End If
	Local start:ULong = MonotonicMicroseconds()
	Local allocations:UInt = ArenaAllocationCount()
	For Local i:Int = 0 Until 12
		scene.phase = i
		Local result:Int
		If renderer Then
			result = renderer.PresentRegion(scene, 0, 0, display.LogicalWidth(), display.LogicalHeight())
		Else
			scene.DrawScene(g, 0, 0, g.Width(), g.Height())
			result = display.Present(frame)
		End If
		If result <= 0 Then RuntimeError "Presentation failed"
	Next
	Local elapsed:ULong = MonotonicMicroseconds() - start
	Local delta:UInt = ArenaAllocationCount() - allocations
	Print "STRIP,frames=12,divisor=" + divisor + ",buffers=" + buffers + ",draw_bytes=" + drawBytes + ..
		",payload_bytes=" + (12 * display.Width() * display.Height() * 2) + ",total_us=" + elapsed + ..
		",scene_us=" + scene.rasterTime + ",arena_allocations=" + delta
End Function

Local config:TST77916Config = TST77916Config.HD18004C18()
Local bus:TQSPIBus = QSPIOpen(0, 14, 16, 17, 18, 19, 15, config.recommendedBusHz)
If Not bus Then RuntimeError "QSPI open failed"
Local display:TST77916Display = TST77916Display.Create(bus, config, 20)
If Not display Or Not display.Initialize() Then RuntimeError "ST77916 initialization failed"
For Local divisor:Int = EachIn [1, 2, 4, 10, 20]
	Measure(display, divisor, 1)
	CollectObjects()
	If divisor > 1 Then
		Measure(display, divisor, 2)
		CollectObjects()
	End If
Next
bus.Close()
