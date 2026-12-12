' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.UI.Cache
?embedded
Import Embedded.UI
Import "native/ui_cache.c"

Private
Extern "C"
	Function PackRegion:Int(cache:Byte Ptr, capacity:Int, src:Byte Ptr, pitch:Int,w:Int,h:Int) = "bmx_ui_cache_pack"
	Function PatchRows:Int(cache:Byte Ptr, capacity:Int, used:Int, src:Byte Ptr, pitch:Int,w:Int,h:Int,top:Int,rows:Int) = "bmx_ui_cache_patch"
	Function UnpackRegion:Int(cache:Byte Ptr, bytes:Int, dst:Byte Ptr, pitch:Int,w:Int,h:Int) = "bmx_ui_cache_unpack"
	Function CopyRegion(dst:Byte Ptr, src:Byte Ptr, pitch:Int, x:Int, y:Int, w:Int, h:Int) = "bmx_ui_cache_copy"
End Extern

Public
Rem
bbdoc: One fixed-budget snapshot of the final RGB565 pixels inside a widget's bounds.
End Rem
Type TUIRegionCache Final
	Private
	Field widget:TUIWidget
	Field storage:Byte[]
	Field revision:Long()
	Field following:TUIRegionCache
	Field x:Int, y:Int, w:Int, h:Int, used:Int, enabled:Int = True
	Field key:Long
	Field hits:Int, misses:Int, overflows:Int, patches:Int
	Field describe:Int(entry:TUIRegionCache, previous:Long, current:Long)
	Field painters:TUIWidget[4]
	Field rects:Int[16]
	Field count:Int, collecting:Int

	Method Ready:Int()
		Local node:TUIWidget = widget
		While node
			If Not node.Visible() Or node.Pressed() Then Return False
			node = node.uiParent
		Wend
		Return True
	End Method

	Public
	Method SetEnabled(value:Int)
		enabled = value
		If Not enabled Then Clear()
	End Method

	Method Clear()
		used = 0
	End Method

	Method BytesUsed:Int()
		Return used
	End Method

	Rem
	bbdoc: Reports successful incremental repaints separately from unchanged hits and full misses.
	End Rem
	Method PatchCount:Int()
		Return patches
	End Method

	Rem
	bbdoc: Optionally describe all changed pixels between the stored and requested revisions.
	about: Call PatchRect for up to four screen rectangles and return True. Return False for a full repaint.
	End Rem
	Method SetPatchHandler(handler:Int(entry:TUIRegionCache, previous:Long, current:Long))
		describe = handler
	End Method

	Rem
	bbdoc: Declares one changed area during the patch callback. Invalid or excess areas force a full repaint.
	about: Omit painter for normal clipped scene rendering. Supply a leaf widget only when
	its Draw method alone replaces every changed pixel, including the old content.
	End Rem
	Method PatchRect(left:Int, top:Int, width:Int, height:Int, painter:TUIWidget = Null)
		If Not collecting Then Return
		If count >= 16 Or left < x Or top < y Or width <= 0 Or height <= 0 Or ..
				left > x+w-width Or top > y+h-height Then
			collecting = False
			Return
		End If
		If painter And (painter.uiContext <> widget.uiContext Or Not painter.Visible() Or ..
				left < painter.uiX Or top < painter.uiY Or left+width > painter.uiX+painter.uiWidth Or top+height > painter.uiY+painter.uiHeight) Then
			collecting = False
			Return
		End If
		painters[count/4] = painter
		rects[count] = left
		rects[count+1] = top
		rects[count+2] = width
		rects[count+3] = height
		count :+ 4
	End Method

	Method HitCount:Int()
		Return hits
	End Method

	Method MissCount:Int()
		Return misses
	End Method

	Method OverflowCount:Int()
		Return overflows
	End Method

	Method _Next:TUIRegionCache()
		Return following
	End Method

	Method _Release()
		used = 0
		enabled = False
		storage = Null
		widget = Null
		following = Null
	End Method

	Method _Setup(owner:TUIWidget, bytes:Int, callback:Long(), tail:TUIRegionCache)
		widget = owner
		storage = New Byte[bytes]
		revision = callback
		following = tail
	End Method

	' Only complete, visible regions may be captured. A larger repaint always
	' draws normally and can prime multiple entries in a single pass.
	Method _Visit:Int(ui:TUICachedContext, raster:TDisplayBuffer, l:Int,t:Int,r:Int,b:Int, save:Int)
		Local entry:TUIRegionCache = Self
		While entry
			Local owner:TUIWidget = entry.widget
			Local matches:Int
			If save Then
				matches = owner.uiX >= l And owner.uiY >= t And owner.uiWidth > 0 And owner.uiHeight > 0 And ..
					owner.uiWidth <= r-owner.uiX And owner.uiHeight <= b-owner.uiY
			Else
				matches = owner.uiX = l And owner.uiY = t And owner.uiWidth = r-l And owner.uiHeight = b-t
			End If
			If matches And entry.enabled Then
				If entry._Transfer(ui,raster,save) Then Return True
			End If
			entry = entry.following
		Wend
		Return False
	End Method

	Private
	Method ResetPainters()
		For Local i:Int = 0 Until count/4
			painters[i] = Null
		Next
		count = 0
	End Method

	Method _Transfer:Int(ui:TUICachedContext, raster:TDisplayBuffer, save:Int)
		Local px:Int = widget.uiX, py:Int = widget.uiY, width:Int = widget.uiWidth, height:Int = widget.uiHeight
		If widget.uiContext <> ui Or Not Ready() Then Return False
		Local focus:TUIWidget = ui.FocusedWidget()
		If focus And focus.X() < px+width And focus.Y() < py+height And ..
				focus.X()+focus.Width() > px And focus.Y()+focus.Height() > py Then Return False
		Local state:Long = revision()
		If state < 0 Then Return False
		Local pitch:Int = raster.Stride()
		Local pixels:Byte Ptr = raster.Pixels()+py*pitch+px*2
		If save Then
			x = px
			y = py
			w = width
			h = height
			key = state
			used = PackRegion(Varptr storage[0],storage.Length,pixels,pitch,w,h)
			If Not used Then overflows :+ 1
		Else
			If used And px = x And py = y And width = w And height = h Then
				Local replay:Int = key = state
				If Not replay And describe Then
					count = 0
					collecting = True
					replay = describe(Self,key,state) And collecting And count > 0
					collecting = False
					If Not replay Then ResetPainters()
				End If
				If replay And UnpackRegion(Varptr storage[0],used,pixels,pitch,w,h) Then
					If key = state Then
						hits :+ 1
						Return True
					End If
					For Local i:Int = 0 Until count Step 4
						ui._Repaint(rects[i],rects[i+1],rects[i+2],rects[i+3],painters[i/4])
						If used Then used = PatchRows(Varptr storage[0],storage.Length,used,pixels,pitch,w,h,rects[i+1]-y,rects[i+3])
					Next
					ResetPainters()
					If Not used Then overflows :+ 1
					key = state
					patches :+ 1
					Return True
				End If
				If replay Then ResetPainters()
			End If
			misses :+ 1
		End If
		Return False
	End Method
End Type

Rem
bbdoc: Optional full-buffer UI with bounded region caching and independent deferred preservation.
End Rem
Type TUICachedContext Extends TUIContext
	Private
	Field back:TDisplayBuffer
	Field canvas:TEmbedded2DContext
	Field entries:TUIRegionCache
	Field deferred:Int, minimumPixels:Int, canReplay:Int
	Field previous:Byte Ptr
	Field left:Int, top:Int, wide:Int, high:Int
	Field copied:Long, avoided:Long

	Method Compatible:Int()
		Return back And canvas.RenderTarget() = back And rootWidget.Visible() And (back.Format() = DisplayPixelFormatRGB565 Or back.Format() = DisplayPixelFormatRGB565BE) And ..
			back.Pixels() And canvas.EffectiveRotation() = 0 And Not canvas.ViewDepth() And ..
			Not canvas.OriginX() And Not canvas.OriginY() And rootWidget.HasOpaqueBackground()
	End Method

	Public
	Method Initialize(context:TEmbedded2DContext, output:TDisplay, theme:TUITheme) Override
		SynchronizeFrame()
		deferred = False
		ReleaseCaches()
		back = context.RenderTarget()
		canvas = context
		Super.Initialize(context,output,theme)
	End Method

	Rem
	bbdoc: Creates a full-buffer UI. Caching and deferred copying are both opt-in.
	End Rem
	Function CreateCached:TUICachedContext(output:TDisplay, theme:TUITheme = Null)
		If Not output Then Return Null
		Local buffer:TDisplayBuffer = output.CreateBuffer()
		If Not buffer Then Return Null
		Local result:TUICachedContext = New TUICachedContext
		result.Initialize(TEmbedded2DContext.Create(buffer,output),output,theme)
		Return result
	End Function

	Rem
	bbdoc: Registers one application-keyed, fixed-budget region. Returns Null for unsupported rasters or invalid arguments.
	about: The callback must describe every contribution to the final pixels, including siblings and
	transient states. Return a negative number to bypass. Widget changes must still schedule damage.
	End Rem
	Method CacheRegion:TUIRegionCache(widget:TUIWidget, bytes:Int, revision:Long())
		If Not widget Or widget.Context() <> Self Or bytes < 4 Or Not revision Or Not Compatible() Then Return Null
		Local entry:TUIRegionCache = New TUIRegionCache
		entry._Setup(widget,bytes,revision,entries)
		entries = entry
		Return entry
	End Method

	Rem
	bbdoc: Releases all registered snapshots and widget references. Register again to reuse the budget.
	End Rem
	Method ReleaseCaches()
		While entries
			Local entry:TUIRegionCache = entries
			entries = entry._Next()
			entry._Release()
		Wend
	End Method

	Method InvalidateAll() Override
		Local entry:TUIRegionCache = entries
		While entry
			entry.Clear()
			entry = entry._Next()
		Wend
		Super.InvalidateAll()
	End Method

	Method _Repaint(x:Int,y:Int,w:Int,h:Int,painter:TUIWidget)
		Local saved:Int = canvas.PushState()
		canvas.SetViewport(x,y,w,h)
		If painter Then
			painter.Draw(canvas)
		Else
			Super.DrawScene(canvas,x,y,w,h)
		End If
		If saved Then canvas.PopState()
	End Method

	Method DrawScene(g:TEmbedded2DContext,x:Int,y:Int,w:Int,h:Int) Override
		If Not canReplay Or x < 0 Or y < 0 Or w > back.Width()-x Or h > back.Height()-y Then
			Super.DrawScene(g,x,y,w,h)
			Return
		End If
		If entries._Visit(Self,back,x,y,x+w,y+h,False) Then Return
		Super.DrawScene(g,x,y,w,h)
		entries._Visit(Self,back,x,y,x+w,y+h,True)
	End Method

	Rem
	bbdoc: Defers copying the largest dirty rectangle until the next render. Requires exclusive display ownership.
	about: Returns False and uses normal presentation without an explicit driver guarantee.
	End Rem
	Method SetDeferredPreservation:Int(value:Int = True, threshold:Int = 1)
		SynchronizeFrame()
		deferred = False
		If Not value Then Return True
		If Not display Or Not Compatible() Or Not display.CanDeferPreservation(back) Then Return False
		minimumPixels = Max(1,threshold)
		deferred = True
		Return True
	End Method

	Method CopiedPixels:Long()
		Return copied
	End Method

	Method AvoidedPixels:Long()
		Return avoided
	End Method

	Rem
	bbdoc: Completes pending preservation before accessing a previously saved raster reference.
	End Rem
	Method SynchronizeFrame()
		If previous Then
			CopyRegion(back.Pixels(),previous,back.Stride(),left,top,wide,high)
			copied :+ Long(wide)*high
			previous = Null
		End If
	End Method

	Method Graphics:TEmbedded2DContext() Override
		SynchronizeFrame()
		Return canvas
	End Method

	Method Frame:TDisplayBuffer() Override
		SynchronizeFrame()
		Return back
	End Method

	Method Close() Override
		SynchronizeFrame()
		deferred = False
		ReleaseCaches()
		Super.Close()
	End Method

	Method Render:Int() Override
		If layoutPending Then Layout()
		If Not invalidCount Then Return False
		' Super.Render applies the same root transform and one clipped viewport per rectangle.
		Local direct:Int = Compatible()
		If previous Then
			If direct Then
				For Local i:Int = 0 Until invalidCount
					If invalidX0[i] <= left And invalidY0[i] <= top And invalidX1[i] >= left+wide And invalidY1[i] >= top+high Then
						avoided :+ Long(wide)*high
						previous = Null
						Exit
					End If
				Next
			End If
			SynchronizeFrame()
		End If
		canReplay = direct And entries And Not overlayWidget And Not visibleToasts.Length
		Local drew:Int = Super.Render()
		canReplay = False
		Return drew
	End Method

	Method _PreserveOthers(skip:Int, count:Int)
		Local dst:Byte Ptr = back.Pixels()
		Local x:Int,y:Int,w:Int,h:Int
		For Local i:Int = 0 Until count
			If i = skip Then Continue
			canvas.DirtyRegion(i,x,y,w,h)
			CopyRegion(dst,previous,back.Stride(),x,y,w,h)
			copied :+ Long(w)*h
		Next
	End Method

	Method SubmitDamage:Int() Override
		Render()
		Local n:Int = canvas.DirtyRegionCount()
		If Not n Or Not display Then Return True
		Local skip:Int = -1, largest:Int = minimumPixels-1
		If deferred And Compatible() And display.CanDeferPreservation(back) Then
			Local x:Int,y:Int,w:Int,h:Int
			For Local i:Int = 0 Until n
				canvas.DirtyRegion(i,x,y,w,h)
				If w*h > largest Then
					skip = i
					largest = w*h
					left = x
					top = y
					wide = w
					high = h
				End If
			Next
		End If
		Local rc:Int
		If skip < 0 Then
			rc = canvas.PresentDirty(display)
		Else
			Local src:Byte Ptr = back.Pixels()
			rc = display.PresentDiscard(back)
			If rc > 0 Then
				previous = src
				_PreserveOthers(skip,n)
				canvas.ResetDirty()
			End If
		End If
		If rc <= 0 Then InvalidateAll()
		Return rc
	End Method
End Type
?
