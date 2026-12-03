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
	Function ChangedRuns:Int(p:Byte Ptr,previous:Byte Ptr,tops:Int Ptr,heights:Int Ptr) = "sharp_scroll_runs"
	Function OpenDMA:Int(hz:Int,buffers:Int,diff:Int) = "sharp_scroll_open"
	Function Slot:Byte Ptr(index:Int) = "sharp_scroll_slot"
	Function StartDMA:Int(index:Int,diff:Int) = "sharp_scroll_start"
	Function FinishDMA:Int() = "sharp_scroll_finish"
	Function CloseDMA:Int() = "sharp_scroll_close"
End Extern

Const Frames:Int = 48
Global reference:UInt[Frames]
Global rates:Int[] = [2000000,2500000,3000000,4000000]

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

Function Blocking(panel:TSharpMemoryDisplay,g:TEmbedded2DContext,hz:Int,diff:Int)
	Local xs:Int[240],ys:Int[240],ws:Int[240],hs:Int[240]
	Local frame:TDisplayBuffer = g.RenderTarget()
	Local previous:Byte[]
	If diff Then previous = New Byte[12000]
	For Local i:Int = 0 Until 240
		ws[i]=400
	Next
	Draw(g,0,"SKY POST   /   NORTH RIDGE")
	Check(panel.Present(frame))
	If diff Then MemCopy(Varptr previous[0],frame.Pixels(),12000)
	Local drawUs:ULong, waitUs:ULong, bytes:Int
	Local mode:String="driver_full"
	If diff Then mode="driver_diff"
	Local allocs:UInt=ArenaAllocationCount()
	Local start:ULong=MonotonicMicroseconds()
	For Local i:Int=0 Until Frames
		Local t:ULong=MonotonicMicroseconds()
		Draw(g,i+1,"SKY POST   /   NORTH RIDGE")
		drawUs:+MonotonicMicroseconds()-t
		Check(FrameHash(frame.Pixels(),50)=reference[i])
		t=MonotonicMicroseconds()
		If diff Then
			Local count:Int=ChangedRuns(frame.Pixels(),Varptr previous[0],Varptr ys[0],Varptr hs[0])
			If count Then
				Check(panel.PresentRegions(frame,Varptr xs[0],Varptr ys[0],Varptr ws[0],Varptr hs[0],count))
				bytes:+2
				For Local n:Int=0 Until count
					bytes:+52*hs[n]
				Next
				MemCopy(Varptr previous[0],frame.Pixels(),12000)
			Else
				Check(panel.ServiceVCOM())
			End If
		Else
			Check(panel.Present(frame))
			bytes:+12482
		End If
		waitUs:+MonotonicMicroseconds()-t
		Delay(0)
	Next
	Report(mode,hz,start,drawUs,waitUs,bytes,allocs)
End Function

Function Queued(hz:Int,count:Int,diff:Int = False)
	Local actual:Int=OpenDMA(hz,count,diff)
	Check(actual)
	Local g:TEmbedded2DContext[2]
	For Local i:Int=0 Until count
		g[i]=Context(TDisplayBuffer.CreateExternal(400,240,DisplayPixelFormatMono1,Slot(i),52))
	Next
	Local mode:String="dma_serial"
	If count=2 Then mode="dma_overlap"
	If diff Then
		mode="dma_overlap_diff"
		Draw(g[1],0,"SKY POST   /   NORTH RIDGE")
		Check(StartDMA(1,False))
		Check(FinishDMA())
	End If
	Local bytes:Int
	Local drawUs:ULong,waitUs:ULong
	Local allocs:UInt=ArenaAllocationCount()
	Local start:ULong=MonotonicMicroseconds()
	For Local i:Int=0 Until Frames
		Local slotIndex:Int=i Mod count
		Local t:ULong=MonotonicMicroseconds()
		Draw(g[slotIndex],i+1,"SKY POST   /   NORTH RIDGE")
		drawUs:+MonotonicMicroseconds()-t
		Check(FrameHash(Slot(slotIndex),52)=reference[i])
		t=MonotonicMicroseconds()
		If count=2 And i>0 Then Check(FinishDMA())
		Local sent:Int=StartDMA(slotIndex,diff)
		Check(sent)
		bytes:+sent
		If count=1 Or i=Frames-1 Then Check(FinishDMA())
		waitUs:+MonotonicMicroseconds()-t
		Delay(0)
	Next
	Report(mode,actual,start,drawUs,waitUs,bytes,allocs)
	Check(CloseDMA())
End Function

InitArt()
Local panel:TSharpMemoryDisplay=OpenSharpMemoryPanel()
Local g:TEmbedded2DContext=Context(RenderTarget())
For Local i:Int=0 Until Frames
	Draw(g,i+1,"SKY POST   /   NORTH RIDGE")
	reference[i]=FrameHash(RenderTarget().Pixels(),50)
Next
For Local i:Int=0 Until rates.Length
	Local actual:Int=Int(SPISetBaudrate(Controller,UInt(rates[i])))
	Check(actual)
	Blocking(panel,g,actual,False)
	Blocking(panel,g,actual,True)
Next
Check(SPIDeinit(Controller))
For Local i:Int=0 Until rates.Length
	Queued(rates[i],1)
	Queued(rates[i],2)
	Queued(rates[i],2,True)
Next
Print "SCROLL,done"

' A finite, labelled visual sweep; return to rated 2 MHz for continuous play.
panel=OpenSharpMemoryPanel()
g=Context(RenderTarget())
Local phase:Int
For Local i:Int=0 Until rates.Length
	Local actual:Int=Int(SPISetBaudrate(Controller,UInt(rates[i])))
	Check(actual)
	Local label:String="SKY POST   /   "+(actual/1000)+" kHz   /   VISUAL CHECK"
	Local untilTime:ULong=MonotonicMilliseconds()+6000
	While MonotonicMilliseconds()<untilTime
		Draw(g,phase,label)
		Check(panel.Present(g.RenderTarget()))
		phase:+1
		Delay(0)
	Wend
Next
Check(SPIDeinit(Controller))
Check(OpenDMA(2000000,2,True))
Local live:TEmbedded2DContext[2]
For Local i:Int=0 Until 2
	live[i]=Context(TDisplayBuffer.CreateExternal(400,240,DisplayPixelFormatMono1,Slot(i),52))
Next
Local label:String="SKY POST   /   NORTH RIDGE   /   2 MHz"
Draw(live[1],phase,label)
Check(StartDMA(1,False))
Local front:Int=1
Local deadline:ULong=MonotonicMicroseconds()
Print "SCROLL,rated_demo"
While True
	phase:+1
	Local back:Int=1-front
	Draw(live[back],phase,label)
	Check(FinishDMA())
	Check(StartDMA(back,True))
	front=back
	deadline:+33333
	Local now:ULong=MonotonicMicroseconds()
	If now<deadline Then
		SleepMicroseconds(deadline-now)
	Else
		deadline=now
	End If
	Delay(0)
Wend
