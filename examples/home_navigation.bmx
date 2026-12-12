' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
' Private to the fixed-layout Korvo demo. This context owns both scanout
' buffers exclusively. Read the completed frame after Render(), before Present().
Type THomeUI Extends TUIContext
	Field panel:TESP32RGBDisplay
	Field deferPage:Int = True
	Field cacheHome:Int = True
	Field snapshot:Byte[] = New Byte[HomeCacheBytes]
	Field used:Int, hits:Int, key:Int
	' Non-owning pointer to the active panel buffer, valid until the next swap.
	Field previous:Byte Ptr
	Field left:Int, top:Int, wide:Int, high:Int
	Field copyUs:UInt

	Method HomeState:Int()
		' Fixed ranges: seven bits per percentage, five for heat and two for preset.
		Return target | (level.Value() Shl 7) | (volume.Value() Shl 14) | ..
			(degrees.Value() Shl 21) | ((mode.SelectedIndex()+1) Shl 26)
	End Method

	Method RememberHome()
		If Not snapshot.Length Then Return
		Local body:TUITabPage = tabs.PageAt(0)
		Local pitch:Int = frame.Stride()
		Local pixels:Byte Ptr = frame.Pixels()+body.Y()*pitch+body.X()*2
		used = PackPage(Varptr snapshot[0],snapshot.Length,pixels,pitch,body.Width(),body.Height())
		key = HomeState()
	End Method

	' Only the unchanged, unpressed Home body is reusable. The tab strip,
	' focus outlines and partial updates always follow the normal paint path.
	Method DrawScene(g:TEmbedded2DContext,x:Int,y:Int,w:Int,h:Int) Override
		If cacheHome And tabs.SelectedIndex() = 0 And Not overlayWidget And Not visibleToasts.Length And ..
				(Not focusedWidget Or TUITabButton(focusedWidget)) Then
			Local body:TUITabPage = tabs.SelectedPage()
			If x = body.X() And y = body.Y() And w = body.Width() And h = body.Height() And ..
					Not lights.Pressed() And Not heating.Pressed() And Not audio.Pressed() And Not mode.Pressed() Then
				Local pitch:Int = frame.Stride()
				Local pixels:Byte Ptr = frame.Pixels()+y*pitch+x*2
				If used And HomeState() = key And UnpackPage(Varptr snapshot[0],used,pixels,pitch,w,h) Then
					hits :+ 1
					Return
				End If
				Super.DrawScene(g,x,y,w,h)
				RememberHome()
				Return
			End If
		End If
		Super.DrawScene(g,x,y,w,h)
	End Method

	' After a swap the previous scanout is writable. Its page is stale until
	' the next render. Skip copying only if that render replaces every pixel.
	Method Render:Int() Override
		If previous Then
			If layoutPending Then Layout()
			If Not invalidCount Then Return False
			Local replaced:Int
			For Local i:Int = 0 Until invalidCount
				If invalidX0[i] <= left And invalidY0[i] <= top And invalidX1[i] >= left+wide And invalidY1[i] >= top+high Then
					replaced = True
					Exit
				End If
			Next
			If Not replaced Then
				Local pitch:Int = frame.Stride()
				Local offset:Int = top*pitch+left*2
				CopyStrip(frame.Pixels()+offset,pitch,previous+offset,pitch,wide*2,high)
			End If
			previous = Null
		End If
		Return Super.Render()
	End Method

	Method SubmitDamage:Int() Override
		Render()
		Local n:Int = graphics.DirtyRegionCount()
		If Not n Then Return True
		Local pageRect:Int = -1
		Local x:Int,y:Int,w:Int,h:Int
		If deferPage And n > 1 Then
			Local body:TUITabPage = tabs.SelectedPage()
			For Local i:Int = 0 Until n
				graphics.DirtyRegion(i,x,y,w,h)
				If x = body.X() And y = body.Y() And w = body.Width() And h = body.Height() Then
					pageRect = i
					left = x
					top = y
					wide = w
					high = h
					Exit
				End If
			Next
		End If
		If pageRect < 0 Then
			Local rc:Int = graphics.PresentDirty(panel)
			copyUs = PreserveUs()
			Return rc
		End If
		Local src:Byte Ptr = frame.Pixels()
		Local pitch:Int = frame.Stride()
		Local rc:Int = panel.PresentPixelsDiscard(src,pitch,frame.Format())
		If rc <= 0 Then Return rc
		Local start:ULong = MonotonicMicroseconds()
		Local dst:Byte Ptr = frame.Pixels()
		For Local i:Int = 0 Until n
			If i = pageRect Then Continue
			graphics.DirtyRegion(i,x,y,w,h)
			Local offset:Int = y*pitch+x*2
			CopyStrip(dst+offset,pitch,src+offset,pitch,w*2,h)
		Next
		previous = src
		graphics.ResetDirty()
		copyUs = MonotonicMicroseconds()-start
		Return rc
	End Method
End Type
