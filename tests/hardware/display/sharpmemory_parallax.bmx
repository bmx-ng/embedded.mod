SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import Embedded.Runtime.Memory
Import Embedded.System.Time
Import "sharpmemory_p4_nano_setup.bmx"
Import "scroll/parallax.c"

Extern "C"
	Function InitArt() = "sharp_scroll_art_init"
	Function Landscape(p:Byte Ptr,stride:Int,phase:Int) = "sharp_scroll_draw"
	Function FrameHash:UInt(p:Byte Ptr,stride:Int) = "sharp_scroll_hash"
End Extern

Const Frames:Int = 48
Global reference:UInt[Frames]
Const BusHz:Int = 2000000

Function Check(ok:Int)
	If ok <= 0 Then RuntimeError "Parallax benchmark failed"
End Function

Function Context:TEmbedded2DContext(buffer:TDisplayBuffer)
	Local g:TEmbedded2DContext = TEmbedded2DContext.Create(buffer)
	g.SetDirtyTracking(False)
	g.SetFont(Spleen5x8Font())
	Return g
End Function

Function Draw(g:TEmbedded2DContext,phase:Int,label:String)
	Local buffer:TDisplayBuffer = g.RenderTarget()
	Landscape(buffer.Pixels(), buffer.Stride(), phase)
	g.SetColorValue(0)
	g.FillRect(0,0,400,15)
	g.SetColorValue($ffffff)
	g.DrawText(label,8,4)
End Function

Function Report(mode:String,hz:Int,start:ULong,drawUs:ULong,waitUs:ULong,bytes:Int,allocs:UInt)
	Local elapsed:ULong = MonotonicMicroseconds()-start
	Local allocations:UInt = ArenaAllocationCount()-allocs
	Print "SCROLL,mode="+mode+",hz="+hz+",frames="+Frames+",total_us="+elapsed+",draw_us="+drawUs+ ..
		",wait_us="+waitUs+",bytes="+bytes+",allocations="+allocations+",final_hash="+reference[Frames-1]
End Function

Function Queued(panel:TSharpMemoryDisplay, g:TEmbedded2DContext)
	Local frame:TDisplayBuffer = g.RenderTarget()
	Draw(g,0,"SKY POST   /   NORTH RIDGE")
	Check(panel.BeginChangedFrame(frame))
	Check(panel.FinishDMA())
	Local drawUs:ULong, waitUs:ULong, bytes:Int
	Local allocs:UInt = ArenaAllocationCount()
	Local start:ULong = MonotonicMicroseconds()
	For Local i:Int = 0 Until Frames
		Local t:ULong = MonotonicMicroseconds()
		Draw(g,i+1,"SKY POST   /   NORTH RIDGE")
		drawUs :+ MonotonicMicroseconds()-t
		Check(FrameHash(frame.Pixels(),frame.Stride()) = reference[i])
		t = MonotonicMicroseconds()
		Check(panel.BeginChangedFrame(frame))
		bytes :+ panel.ChangedFrameWireBytes()
		If i = Frames-1 Then Check(panel.FinishDMA())
		waitUs :+ MonotonicMicroseconds()-t
		Delay(0)
	Next
	Report("driver_dma_overlap_diff",BusHz,start,drawUs,waitUs,bytes,allocs)
End Function

Function VerifyDMA(panel:TSharpMemoryDisplay, frame:TDisplayBuffer)
	Check(panel.BeginChangedFrame(frame))
	Check(panel.ChangedFrameWireBytes() = 12482)
	Local pixels:Byte Ptr = frame.Pixels()
	pixels[0] :~ $80
	pixels[239*frame.Stride()] :~ $01
	Check(panel.BeginChangedFrame(frame))
	Check(panel.ChangedFrameWireBytes() = 106)
	Check(panel.BeginChangedFrame(frame))
	Check(panel.ChangedFrameWireBytes() <= 2)
	pixels[0] :~ $80
	Check(panel.PresentRegion(frame,0,0,1,1))
	Check(panel.BeginChangedFrame(frame))
	Check(panel.ChangedFrameWireBytes() <= 2)
	Check(panel.FinishDMA())
End Function

InitArt()
Local config:TSharpMemoryConfig = TSharpMemoryConfig.Adafruit400x240()
Local panel:TSharpMemoryDisplay = TSharpMemoryDisplay.OpenDMA(Controller,ClockPin,TransmitPin,ChipSelectPin,config,BusHz)
If Not panel Then RuntimeError "Unable to open the Sharp DMA display"
Local frame:TDisplayBuffer = panel.CreateBuffer()
Local g:TEmbedded2DContext = Context(frame)
VerifyDMA(panel,frame)
For Local i:Int = 0 Until Frames
	Draw(g,i+1,"SKY POST   /   NORTH RIDGE")
	reference[i] = FrameHash(frame.Pixels(),frame.Stride())
Next
Queued(panel,g)
frame.Pixels()[0] :~ $80
Check(panel.BeginChangedFrame(frame))
Check(panel.CloseDMA())
Check(panel.CloseDMA())
panel = TSharpMemoryDisplay.OpenDMA(Controller,ClockPin,TransmitPin,ChipSelectPin,config,BusHz)
If Not panel Then RuntimeError "Unable to reopen the Sharp DMA display"
Print "SCROLL,done"

Local phase:Int
Local deadline:ULong = MonotonicMicroseconds()
Print "SCROLL,rated_demo"
While True
	Draw(g,phase,"SKY POST   /   NORTH RIDGE   /   2 MHz")
	Check(panel.BeginChangedFrame(frame))
	phase :+ 1
	deadline :+ 33333
	Local now:ULong = MonotonicMicroseconds()
	If now < deadline Then
		SleepMicroseconds(deadline-now)
	Else
		deadline = now
	End If
	Delay(0)
Wend
