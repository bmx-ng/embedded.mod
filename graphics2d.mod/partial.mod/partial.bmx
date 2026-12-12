' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib

SuperStrict
Module Embedded.Graphics2D.Partial
?embedded
Import Embedded.Graphics2D

Private

Type TPartialCanvas Extends TDisplayBuffer
	Field strip:TDisplayBuffer
	Field canvasWidth:Int
	Field canvasHeight:Int
	Field left:Int
	Field top:Int

	Method Width:Int() Override
		Return canvasWidth
	End Method

	Method Height:Int() Override
		Return canvasHeight
	End Method

	Method Format:Int() Override
		Return strip.Format()
	End Method

	Method RasterWindow:TDisplayBuffer(windowX:Int Var, windowY:Int Var) Override
		windowX = left
		windowY = top
		Return strip
	End Method

	Method Clear(color:UInt = 0) Override
		strip.Clear(color)
	End Method

	Method SetPixel(x:Int, y:Int, color:UInt = $ffffff) Override
		strip.SetPixel(x - left, y - top, color)
	End Method

	Method Pixel:UInt(x:Int, y:Int) Override
		Return strip.Pixel(x - left, y - top)
	End Method

	Method FillRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff) Override
		strip.FillRect(x - left, y - top, width, height, color)
	End Method

	Method DrawRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff) Override
		strip.DrawRect(x - left, y - top, width, height, color)
	End Method

	Method DrawLine(x0:Int, y0:Int, x1:Int, y1:Int, color:UInt = $ffffff) Override
		strip.DrawLine(x0 - left, y0 - top, x1 - left, y1 - top, color)
	End Method

	Method DrawPolyline(x:Int Ptr, y:Int Ptr, count:Int, offsetX:Int, offsetY:Int, ..
			clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		strip.DrawPolyline(x, y, count, offsetX - left, offsetY - top, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method DrawCoverageLine(color:UInt, l:Int,t:Int,r:Int,b:Int,x0:Int,y0:Int,x1:Int,y1:Int) Override
		strip.DrawCoverageLine(color,l-left,t-top,r-left,b-top,x0-left,y0-top,x1-left,y1-top)
	End Method

	Method DrawCoverageArc(color:UInt, l:Int,t:Int,r:Int,b:Int,cx:Int,cy:Int,radius:Int,start:Int,sweep:Int,width:Int) Override
		strip.DrawCoverageArc(color,l-left,t-top,r-left,b-top,cx-left,cy-top,radius,start,sweep,width)
	End Method

	Method DrawCoverageMask(mask:Byte Ptr, pitch:Int, w:Int, h:Int, bits:Int, x:Int, y:Int, scale:Int, ..
			l:Int, t:Int, r:Int, b:Int, color:UInt) Override
		strip.DrawCoverageMask(mask,pitch,w,h,bits,x-left,y-top,scale,l-left,t-top,r-left,b-top,color)
	End Method

	Method DrawMono1Mask(mask:Byte Ptr, maskStride:Int, maskWidth:Int, maskHeight:Int, ..
			x:Int, y:Int, scale:Int, clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, ..
			color:UInt = $ffffff) Override
		strip.DrawMono1Mask(mask, maskStride, maskWidth, maskHeight, x - left, y - top, scale, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method DrawCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		strip.DrawCircle(centerX - left, centerY - top, radius, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method FillCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		strip.FillCircle(centerX - left, centerY - top, radius, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method DrawRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		strip.DrawRoundRect(x - left, y - top, width, height, radius, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method FillRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		strip.FillRoundRect(x - left, y - top, width, height, radius, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

	Method DrawArc(centerX:Int, centerY:Int, radius:Int, startDegrees:Int, ..
			sweepDegrees:Int, lineWidth:Int, clipX:Int, clipY:Int, clipWidth:Int, ..
			clipHeight:Int, color:UInt = $ffffff) Override
		strip.DrawArc(centerX - left, centerY - top, radius, startDegrees, sweepDegrees, lineWidth, clipX - left, clipY - top, clipWidth, clipHeight, color)
	End Method

End Type

Public

Rem
bbdoc: Reconstructs the specified logical damage from current application state.
about: Draw in full canvas coordinates. Initialize the background and balance all
saved states and views. Rendering may repeat. Update application state before
presentation. The context and canvas belong to the presenter.
End Rem
Interface IEmbedded2DScene
	Method DrawScene(graphics:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
End Interface

Rem
bbdoc: A scene that reconstructs pixels using its original logical clipping state.
about: DrawScene receives the strip bounds for culling. The physical strip limits
writes, so requested damage need not change line endpoints or their raster phase.
End Rem
Interface IEmbedded2DClippedScene
End Interface

Rem
bbdoc: Presents replayable Graphics2D scenes through one reusable strip.
End Rem
Type TPartial2DRenderer Final
	Private
	Field canvas:TPartialCanvas
	Field context:TEmbedded2DContext
	Field display:TDisplay
	Field presenting:Int
	Field spare:TDisplayBuffer
	Field adaptive:Int
	Field compact:Int
	Field allocatedBytes:Int

	Public
	Rem
	bbdoc: Allocates one physical display-width strip with the requested number of rows.
	End Rem
	Function Create:TPartial2DRenderer(display:TDisplay, rows:Int, buffers:Int = 1)
		If Not display Or Not display.HasCapability(DisplayCapabilityLocalPresent) Then Return Null
		If buffers < 1 Or buffers > 2 Then Return Null
		If buffers = 2 And Not display.HasCapability(DisplayCapabilityQueuedLocalPresent) Then Return Null
		If rows <= 0 Or rows > display.Height() Then Return Null
		Local alignment:Int = display.LocalRowAlignment()
		If alignment < 1 Then Return Null
		If rows < display.Height() And rows Mod alignment Then Return Null
		Local stride:Int = DisplayMinimumStride(display.Width(), display.PreferredPixelFormat())
		If stride <= 0 Or Long(stride) * rows > $7fffffff Then Return Null
		Local strip:TDisplayBuffer = TDisplayBuffer.Create(display.Width(), rows, display.PreferredPixelFormat())
		If Not strip Then Return Null
		Local result:TPartial2DRenderer = CreateWithBuffer(display, strip)
		If result Then result.compact = strip.Format() = DisplayPixelFormatRGB565BE
		If result And buffers = 2 Then
			result.spare = TDisplayBuffer.Create(display.Width(), rows, display.PreferredPixelFormat())
			If Not result.spare Then Return Null
			result.allocatedBytes :+ result.spare.Size()
		End If
		Return result
	End Function

	Rem
	bbdoc: Allocates a single managed adaptive workspace with the byte budget of a full-width strip.
	about: rows specifies full-width capacity. Narrow damage can use taller tiles.
	End Rem
	Function CreateAdaptive:TPartial2DRenderer(display:TDisplay, rows:Int)
		Local renderer:TPartial2DRenderer = Create(display, rows)
		If renderer Then
			renderer.compact = False
			renderer.adaptive = True
		End If
		Return renderer
	End Function

	Rem
	bbdoc: Replays through a caller-supplied physical display-width strip.
	about: External pixel memory must remain valid for the renderer's lifetime.
	End Rem
	Function CreateWithBuffer:TPartial2DRenderer(display:TDisplay, strip:TDisplayBuffer)
		If Not display Or Not strip Or Not display.HasCapability(DisplayCapabilityLocalPresent) Then Return Null
		If strip.Width() <> display.Width() Or strip.Height() <= 0 Or strip.Height() > display.Height() Or ..
				strip.Format() <> display.PreferredPixelFormat() Or Not strip.Pixels() Then Return Null
		Local alignment:Int = display.LocalRowAlignment()
		If alignment < 1 Then Return Null
		If strip.Height() < display.Height() And strip.Height() Mod alignment Then Return Null
		Local result:TPartial2DRenderer = New TPartial2DRenderer
		result.canvas = New TPartialCanvas
		result.canvas.strip = strip
		result.allocatedBytes = strip.Size()
		result.canvas.canvasWidth = display.Width()
		result.canvas.canvasHeight = display.Height()
		result.display = display
		result.context = TEmbedded2DContext.Create(result.canvas, display)
		Return result
	End Function

	Rem
	bbdoc: Replays through a single fixed external workspace using a packed tile sized for each damage region.
	about: Supply storage for at least one aligned band of full-width rows.
	The pointer must remain valid for the renderer's lifetime. The same byte
	budget accommodates taller tiles on narrow damage. Transfers are synchronous.
	End Rem
	Function CreateWithWorkspace:TPartial2DRenderer(display:TDisplay, pixels:Byte Ptr, bytes:Int)
		If Not display Or Not pixels Or bytes <= 0 Then Return Null
		Local stride:Int = DisplayMinimumStride(display.Width(), display.PreferredPixelFormat())
		Local align:Int = display.LocalRowAlignment()
		If stride <= 0 Or align < 1 Then Return Null
		Local rows:Int = Min(display.Height(), bytes / stride)
		If rows < display.Height() Then rows :- rows Mod align
		Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternalScratch(display.Width(), rows, ..
			display.PreferredPixelFormat(), pixels, bytes)
		Local renderer:TPartial2DRenderer = CreateWithBuffer(display, buffer)
		If renderer Then
			renderer.adaptive = True
			renderer.allocatedBytes = bytes
		End If
		Return renderer
	End Function

	Method Graphics:TEmbedded2DContext()
		Return context
	End Method

	Method BufferBytes:Int()
		Return allocatedBytes
	End Method

	Rem
	bbdoc: Reconstructs and synchronously submits a rectangle in root screen coordinates.
	about: Pass a balanced context at root rotation zero. Each strip starts with
	the same graphics state and zero-filled pixels. Retry the region on failure.
	End Rem
	Method PresentRegion:Int(scene:IEmbedded2DScene, x:Int, y:Int, width:Int, height:Int)
		Return PresentRegionOnColor(scene, x, y, width, height, 0)
	End Method

	Rem
	bbdoc: Reconstructs a rectangle with a solid initial background on each reusable strip.
	about: The background is an $RRGGBB raster clear colour. It also covers any
	driver-required row or page expansion. DrawScene receives those expanded bounds.
	A scene can immediately draw its foreground over this colour on every replay.
	End Rem
	Method PresentRegionOnColor:Int(scene:IEmbedded2DScene, x:Int, y:Int, width:Int, height:Int, background:UInt)
		If Not scene Or presenting Or x < 0 Or y < 0 Or width <= 0 Or height <= 0 Or ..
				width > display.LogicalWidth() - x Or height > display.LogicalHeight() - y Then Return DisplayErrorInvalidArgument
		If context.RenderTarget() <> canvas Or context.Display() <> display Or context.ViewDepth() Or context.Rotation() Then Return DisplayErrorInvalidArgument
		context.SetRotation(0)
		Local x0:Int, y0:Int, x1:Int, y1:Int
		context.ScreenToPhysical(x, y, x0, y0)
		context.ScreenToPhysical(x + width - 1, y + height - 1, x1, y1)
		canvas.left = Min(x0, x1)
		Local firstRow:Int = Min(y0, y1)
		Local lastRow:Int = Max(y0, y1)
		Local columns:Int = Abs(x1 - x0) + 1
		Local alignment:Int = display.LocalRowAlignment()
		Local fullRows:Int = display.LocalRequiresFullRows()
		If fullRows Then
			canvas.left = 0
			columns = display.Width()
		End If
		If alignment > 1 Or fullRows Then
			firstRow :- firstRow Mod alignment
			lastRow = Min(Long(display.Height()) - 1, Long(lastRow) + alignment - 1 - lastRow Mod alignment)
			context.PhysicalToScreen(canvas.left, firstRow, x0, y0)
			context.PhysicalToScreen(canvas.left + columns - 1, lastRow, x1, y1)
			x = Min(x0, x1)
			y = Min(y0, y1)
			width = Abs(x1 - x0) + 1
			height = Abs(y1 - y0) + 1
		End If
		If adaptive Then
			Local pitch:Int = DisplayMinimumStride(columns, canvas.strip.Format())
			If pitch <= 0 Or alignment < 1 Then Return DisplayErrorInvalidArgument
			Local damagedRows:Int = lastRow - firstRow + 1
			Local rows:Int = Min(damagedRows, allocatedBytes / pitch)
			If rows < damagedRows Then rows :- rows Mod alignment
			If Not canvas.strip.SetPackedLayout(columns, rows) Then Return DisplayErrorInvalidArgument
		End If
		Local result:Int = True
		Local pending:Int
		Local originalClip:Int = IEmbedded2DClippedScene(scene) <> Null
		presenting = True
		For Local row:Int = firstRow To lastRow Step canvas.strip.Height()
			canvas.top = row
			If compact Then
				' Keep row starts word-aligned for DMA when the damaged width is odd.
				Local packedWidth:Int = Min(display.Width(), columns + (columns & 1))
				If packedWidth <> canvas.strip.Width() And Not canvas.strip.SetPackedLayout(packedWidth, canvas.strip.Height()) Then
					result = DisplayErrorInvalidArgument
					Exit
				End If
			End If
			If adaptive And background = 0 Then
				' Adaptive workspaces use a packed raster in every supported format.
				MemClear(canvas.strip.Pixels(), Size_T(canvas.strip.Size()))
			Else
				canvas.strip.Clear(background)
			End If
			If Not context.PushState() Then
				result = DisplayErrorInvalidArgument
				Exit
			End If
			If Not originalClip Then context.SetViewport(x, y, width, height)
			Local rows:Int = Min(canvas.strip.Height(), lastRow - row + 1)
			Local sx0:Int, sy0:Int, sx1:Int, sy1:Int
			context.PhysicalToScreen(canvas.left, row, sx0, sy0)
			context.PhysicalToScreen(canvas.left + columns - 1, row + rows - 1, sx1, sy1)
			scene.DrawScene(context, Min(sx0, sx1), Min(sy0, sy1), Abs(sx1 - sx0) + 1, Abs(sy1 - sy0) + 1)
			context.PopState()
			If spare Then
				If pending Then
					result = display.FinishLocalRegion()
					pending = False
					If result <= 0 Then Exit
				End If
				result = display.BeginLocalRegion(canvas.strip, canvas.left, row, columns, rows)
				If result > 0 Then
					pending = True
					Local submitted:TDisplayBuffer = canvas.strip
					canvas.strip = spare
					spare = submitted
				End If
			Else
				result = display.PresentLocalPixels(canvas.strip.Pixels(), canvas.strip.Stride(), canvas.strip.Format(), ..
					canvas.left, row, columns, rows)
			End If
			If result <= 0 Then Exit
		Next
		If pending Then
			Local finished:Int = display.FinishLocalRegion()
			If result > 0 Then result = finished
		End If
		presenting = False
		Return result
	End Method
End Type


?
