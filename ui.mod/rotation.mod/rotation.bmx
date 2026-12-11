' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.UI.Rotation
?embedded
Import Embedded.UI

Private
Extern "C"
	Function RotationAxes(angle10:Int, cosine:Int Var, sine:Int Var) = "bmx_graphics2d_rotation_axes"
End Extern

Type TRotationContent Extends TUIContext
	Field painting:Int

	Method RequestLayout() Override
		Super.RequestLayout()
		If inputHost And Not painting Then inputHost.Invalidate()
	End Method

	Method InvalidateAll() Override
		Super.InvalidateAll()
		If inputHost And Not painting Then inputHost.Invalidate()
	End Method

	Method InvalidateRect(x:Int, y:Int, width:Int, height:Int) Override
		Super.InvalidateRect(x, y, width, height)
		If Not inputHost Or painting Or invalidCount = 0 Then Return
		If layoutPending Or graphics.Rotation() Or graphics.ViewDepth() Or graphics.OriginX() Or graphics.OriginY() Then
			inputHost.Invalidate()
			Return
		End If
		' InvalidateRect appends the clipped, possibly merged repaint rectangle.
		Local i:Int = invalidCount - 1
		TUIRotatedGroup(inputHost)._InvalidateSource(invalidX0[i], invalidY0[i], invalidX1[i], invalidY1[i])
	End Method
End Type

Public
Rem
bbdoc: A widget that rotates a live widget tree within a fixed layout slot.
about: The subtree has its own layout coordinates and opaque RGB565 background.
The source is cached between repaints. Angles use clockwise tenths of a degree.
End Rem
Type TUIRotatedGroup Extends TUIWidget Final
	Private
	Field content:TRotationContent
	Field image:TEmbeddedImage
	Field cosine:Int = 65536, sine:Int
	Field angle10:Int
	Field pivotX:Int, pivotY:Int

	Public
	Rem
	bbdoc: Allocates a reusable width by height RGB565 source and requests a matching layout slot.
	about: Pass the parent context's theme to share its styles. SetSize can reserve
	a larger slot to accommodate rotated corners. Source dimensions stay fixed.
	End Rem
	Function Create:TUIRotatedGroup(width:Int, height:Int, theme:TUITheme = Null)
		If width <= 0 Or height <= 0 Or Long(width) * height > $3fffffff Then Return Null
		Local buffer:TDisplayBuffer = TDisplayBuffer.Create(width, height, DisplayPixelFormatRGB565)
		If Not buffer Then Return Null
		Local group:TUIRotatedGroup = New TUIRotatedGroup
		group.image = TEmbeddedImage.FromRGB565Buffer(buffer)
		group.content = New TRotationContent
		group.content.Initialize(TEmbedded2DContext.Create(buffer), Null, theme)
		group.content.inputHost = group
		group.pivotX = width / 2
		group.pivotY = height / 2
		group.SetSize(width, height)
		Return group
	End Function

	Rem
	bbdoc: Returns the source tree's root. Add nested widgets here in ordinary layout coordinates.
	End Rem
	Method Root:TUIColumn()
		Return content.Root()
	End Method

	Rem
	bbdoc: Sets clockwise rotation in tenths of a degree around the source pivot.
	End Rem
	Method SetRotation(degrees10:Int)
		degrees10 = degrees10 Mod 3600
		If degrees10 < 0 Then degrees10 :+ 3600
		If degrees10 = angle10 Then Return
		angle10 = degrees10
		RotationAxes(angle10, cosine, sine)
		Invalidate()
	End Method

	Rem
	bbdoc: Sets the source pixel that remains stationary during rotation.
	about: The unrotated source is centered within the group's layout slot.
	End Rem
	Method SetPivot(x:Int, y:Int)
		If pivotX = x And pivotY = y Then Return
		pivotX = x
		pivotY = y
		Invalidate()
	End Method

	Method _InvalidateSource(x0:Int, y0:Int, x1:Int, y1:Int)
		Local left:Int = X() + (Width() - image.Width()) / 2
		Local top:Int = Y() + (Height() - image.Height()) / 2
		If angle10 = 0 Then
			_InvalidateArea(left + x0, top + y0, left + x1, top + y1)
			Return
		End If
		' The destination pivot is unchanged. Express the source pivot relative
		' to the dirty subrectangle and use the image sampler's texel bounds.
		Local w:Int, h:Int, dx:Int, dy:Int
		If Long(pivotX) - x0 >= -2147483648:Long And Long(pivotY) - y0 >= -2147483648:Long And ..
			RotatedImageBounds(left + pivotX, top + pivotY, x1 - x0, y1 - y0, ..
				pivotX - x0, pivotY - y0, angle10, dx, dy, w, h) Then
			_InvalidateArea(dx, dy, dx + w, dy + h)
		Else
			Invalidate()
		End If
	End Method

	Method _HostedUI:TUIContext() Override
		Return content
	End Method

	Method _MapToContent:Int(x:Int Var, y:Int Var) Override
		Local inside:Int = Contains(x, y)
		Local dx:Long = Long(x) - X() - (Width() - image.Width()) / 2 - pivotX
		Local dy:Long = Long(y) - Y() - (Height() - image.Height()) / 2 - pivotY
		Local u:Long = Long(pivotX) + ((32768 + dx * cosine + dy * sine) Sar 16)
		Local v:Long = Long(pivotY) + ((32768 - dx * sine + dy * cosine) Sar 16)
		x = Int(u)
		y = Int(v)
		Return inside And u >= 0 And u < image.Width() And v >= 0 And v < image.Height()
	End Method

	Method Draw(graphics:TEmbedded2DContext) Override
		If Not content Then Return
		If content.layoutPending Or content.invalidCount Then
			content.painting = True
			content.Render()
			content.painting = False
		End If
		Local vx:Int = graphics.ViewportX(), vy:Int = graphics.ViewportY()
		Local vw:Int = graphics.ViewportWidth(), vh:Int = graphics.ViewportHeight()
		Local left:Int = Max(X(), vx)
		Local top:Int = Max(Y(), vy)
		Local right:Int = Min(X() + Width(), vx + vw)
		Local bottom:Int = Min(Y() + Height(), vy + vh)
		If left >= right Or top >= bottom Then Return
		Local tint:UInt = graphics.Color()
		graphics.SetViewport(left, top, right - left, bottom - top)
		graphics.SetColorValue($ffffff)
		graphics.DrawImageRotated(image, X() + (Width() - image.Width()) / 2 + pivotX, ..
			Y() + (Height() - image.Height()) / 2 + pivotY, pivotX, pivotY, angle10)
		graphics.SetColorValue(tint)
		graphics.SetViewport(vx, vy, vw, vh)
	End Method
End Type
?
