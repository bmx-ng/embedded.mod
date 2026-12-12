' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import Embedded.UI.Cache

Function Check(ok:Int, message:String)
	If Not ok Then RuntimeError message
End Function

Global version:Long = 1
Function Key:Long()
	Return version
End Function

Type TPaint Extends TUIWidget
	Field paints:Int, stripe:Int
	Field colour:UInt = $ff0000
	Method Draw(g:TEmbedded2DContext) Override
		paints :+ 1
		g.SetColorValue(colour)
		g.FillRect(X(),Y(),Width(),Height())
		If stripe Then
			g.SetColorValue($0000ff)
			g.FillRect(X()+4,Y()+1,1,Height()-2)
		End If
	End Method
End Type

Type TPair Extends TDisplay
	Field a:Byte[] = New Byte[80*31], b:Byte[] = New Byte[80*31]
	Field buffer:TDisplayBuffer, scan:Byte Ptr
	Field supported:Int, fail:Int, swaps:Int
	Method Width:Int() Override
		Return 37
	End Method
	Method Height:Int() Override
		Return 31
	End Method
	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatRGB565
	End Method
	Method SetEnabled:Int(enabled:Int) Override
		Return True
	End Method
	Method CreateBuffer:TDisplayBuffer() Override
		scan = Varptr b[0]
		buffer = TDisplayBuffer.CreateExternal(37,31,PreferredPixelFormat(),Varptr a[0],80)
		Return buffer
	End Method
	Method Capabilities:Int() Override
		Return DisplayCapabilityDiscardPresent | DisplayCapabilityBufferSwap
	End Method
	Method CanDeferPreservation:Int(source:TDisplayBuffer) Override
		Return supported And source = buffer
	End Method
	Method PresentPixels:Int(p:Byte Ptr,pitch:Int,fmt:Int,x:Int,y:Int,w:Int,h:Int) Override
		For Local row:Int = y Until y+h
			MemCopy(scan+row*pitch+x*2,p+row*pitch+x*2,Size_T(w*2))
		Next
		Return True
	End Method
	Method PresentPixelsDiscard:Int(p:Byte Ptr,pitch:Int,fmt:Int) Override
		If fail Then Return DisplayErrorGeneric
		Check(p = buffer.Pixels() And buffer.RetargetExternal(scan),"Retarget")
		scan = p
		swaps :+ 1
		Return True
	End Method
End Type

Global leaf:TPaint
Function DescribeDamage:Int(entry:TUIRegionCache, previous:Long, current:Long)
	Check(previous < current,"Revision order")
	If current = 7 Then
		entry.PatchRect(4,1,1,9,leaf)
		Return True
	End If
	entry.PatchRect(0,0,37,4)
	entry.PatchRect(0,4,37,7)
	Select current
		Case 4
			entry.PatchRect(-1,0,1,1)
		Case 5
			For Local i:Int = 1 To 3
				entry.PatchRect(0,0,1,1)
			Next
		Case 6
			Return False
	End Select
	Return True
End Function

Local panel:TPair = New TPair
Local ui:TUICachedContext = TUICachedContext.CreateCached(panel)
Local first:TPaint = New TPaint, last:TPaint = New TPaint
first.SetHeight(11)
last.SetHeight(6)
ui.Root().SetGap(4)
ui.Root().Add(first)
ui.Root().Add(last)
Local cache:TUIRegionCache = ui.CacheRegion(first,44,Key)
Local tiny:TUIRegionCache = ui.CacheRegion(last,4,Key)
Check(cache And tiny And Not ui.CacheRegion(first,0,Key),"Cache budget")
Check(Not ui.SetDeferredPreservation(),"Ordinary discard is insufficient")
Check(ui.Present() > 0 And cache.BytesUsed() = 44 And tiny.OverflowCount() = 1,"Prime and overflow")
panel.supported = True
Check(ui.SetDeferredPreservation(),"Double buffer negotiation")
first.Invalidate()
Check(ui.Present() > 0 And first.paints = 1 And cache.HitCount() = 1,"Cache hit")
first.colour = $00ff00
version :+ 1
first.Invalidate()
last.colour = $0000ff
last.Invalidate()
Check(ui.Present() > 0 And cache.MissCount() = 1 And first.paints = 2,"Revision miss")
Check(ui.AvoidedPixels() = 407 And ui.CopiedPixels() = 222,"Skip covered damage and copy other region")
ui.InvalidateRect(3,2,4,2)
Check(ui.Present() > 0 And ui.CopiedPixels() = 629,"Partial repair")
Check(ui.Frame().Pixel(32,9) = $00ff00 And ui.Frame().Pixel(2,16) = $0000ff,"Frame read barrier")
Check(ui.CopiedPixels() = 637,"Synchronized once")
version = -1
first.Invalidate()
Local before:Int = first.paints
Check(ui.Present() > 0 And first.paints = before+1,"Revision bypass")
Check(ui.SetDeferredPreservation(False) And ui.CopiedPixels() = 1044,"Disable drains repair")
version = 2
ui.InvalidateAll()
Check(ui.Present() > 0,"Full redraw")
Local popup:TUIColumn = New TUIColumn
Check(ui.ShowOverlay(popup,0,0,20,10),"Overlay")
first.Invalidate()
before = first.paints
Check(ui.Present() > 0 And first.paints > before,"Overlay bypass")
ui.DismissOverlay()
ui.Present()
Check(ui.SetDeferredPreservation(),"Enable")
panel.fail = True
first.Invalidate()
Check(ui.Present() <= 0,"Error")
panel.fail = False
Check(ui.Present() > 0 And ui.Frame().Pixel(32,9) = $00ff00,"Retry")
Local swaps:Int = panel.swaps
Check(ui.SetDeferredPreservation(True,408),"Threshold setup")
first.Invalidate()
Check(ui.Present() > 0 And panel.swaps = swaps,"Below threshold")
first.SetFocusable(True)
Check(ui.SetFocus(first),"Focus")
before = first.paints
Check(ui.Present() > 0 And first.paints > before,"Focus bypass")
ui.ClearFocus()
first._SetPressed(True)
before = first.paints
Check(ui.Present() > 0 And first.paints > before,"Pressed bypass")
first._SetPressed(False)
ui.Present()
cache.SetPatchHandler(DescribeDamage)
version = 3
first.colour = $ff0000
first.Invalidate()
Check(ui.Present() > 0 And cache.PatchCount() = 1 And cache.BytesUsed() = 44,"Two patch bands")
Check(ui.Frame().Pixel(1,0) = $ff0000 And ui.Frame().Pixel(36,10) = $ff0000,"Both bands drawn")
before = first.paints
ui.Frame().SetPixel(4,8,$0000ff)
first.Invalidate()
Check(ui.Present() > 0 And first.paints = before And ui.Frame().Pixel(4,8) = $ff0000,"Replay updated runs")
For Local bad:Int = 4 To 6
	version = bad
	first.Invalidate()
	before = first.paints
	Check(ui.Present() > 0 And first.paints = before+1 And cache.PatchCount() = 1,"Reject invalid patch")
Next
leaf = first
version = 7
first.stripe = True
first.Invalidate()
Check(ui.Present() > 0 And cache.PatchCount() = 2 And cache.OverflowCount() = 1 And Not cache.BytesUsed(),"Patch overflow")
Check(ui.Frame().Pixel(4,9) = $0000ff And ui.Frame().Pixel(5,9) = $ff0000,"Direct clipped leaf")
first.stripe = False
version = 8
first.Invalidate()
Check(ui.Present() > 0 And cache.BytesUsed() = 44 And ui.Frame().Pixel(4,9) = $ff0000,"Recover after overflow")
ui.ReleaseCaches()
before = first.paints
first.Invalidate()
Check(ui.Present() > 0 And first.paints > before And cache.BytesUsed() = 0,"Release")
ui.Close()

For Local fmt:Int = EachIn [DisplayPixelFormatRGB565BE, DisplayPixelFormatMono1, DisplayPixelFormatRGB888]
	Local raster:TDisplayBuffer = TDisplayBuffer.Create(37,31,fmt)
	Local localUI:TUICachedContext = New TUICachedContext
	localUI.Initialize(TEmbedded2DContext.Create(raster),Null,TUITheme.Dark())
	Local paint:TPaint = New TPaint
	paint.SetHeight(10)
	localUI.Root().Add(paint)
	Local slot:TUIRegionCache = localUI.CacheRegion(paint,128,Key)
	Check(Not localUI.SetDeferredPreservation(),"No scanout")
	localUI.Render()
	paint.Invalidate()
	localUI.Render()
	If fmt = DisplayPixelFormatRGB565BE Then
		Check(slot And slot.HitCount() = 1 And raster.Pixel(0,0) = $ff0000,"Big-endian replay")
		localUI.Graphics().SetRotation(180)
		paint.Invalidate()
		localUI.Render()
		Check(paint.paints = 2 And raster.Pixel(36,30) = $ff0000,"Rotated fallback")
	Else
		Check(Not slot And paint.paints = 2,"Ordinary raster fallback")
	End If
	localUI.Close()
Next
Print "UI cached rendering: PASS"
