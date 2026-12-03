' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"

Type TProfileRaster Extends TDisplayBuffer
	Field backing:TDisplayBuffer
	Field rasterUs:ULong, clearUs:ULong
	Field arcUs:ULong, glyphUs:ULong, polylineUs:ULong
	Field calls:Int

	Method Width:Int() Override
		Return backing.Width()
	End Method

	Method Height:Int() Override
		Return backing.Height()
	End Method

	Method Stride:Int() Override
		Return backing.Stride()
	End Method

	Method Format:Int() Override
		Return backing.Format()
	End Method

	Method Size:Int() Override
		Return backing.Size()
	End Method

	Method Pixels:Byte Ptr() Override
		Return backing.Pixels()
	End Method

	Method Clear(color:UInt = 0) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.Clear(color)
		clearUs :+ MonotonicMicroseconds() - start
	End Method

	Method SetPixel(x:Int, y:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.SetPixel(x, y, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method Pixel:UInt(x:Int, y:Int) Override
		Return backing.Pixel(x, y)
	End Method

	Method FillRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.FillRect(x, y, width, height, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method DrawRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawRect(x, y, width, height, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method DrawMono1Mask(mask:Byte Ptr, maskStride:Int, maskWidth:Int, maskHeight:Int, ..
			x:Int, y:Int, scale:Int, clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, ..
			color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawMono1Mask(mask, maskStride, maskWidth, maskHeight, x, y, scale, clipX, clipY, clipWidth, clipHeight, color)
		Local elapsed:ULong = MonotonicMicroseconds() - start
		rasterUs :+ elapsed
		glyphUs :+ elapsed
		calls :+ 1
	End Method

	Method DrawCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawCircle(centerX, centerY, radius, clipX, clipY, clipWidth, clipHeight, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method FillCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.FillCircle(centerX, centerY, radius, clipX, clipY, clipWidth, clipHeight, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method DrawArc(centerX:Int, centerY:Int, radius:Int, startDegrees:Int, ..
			sweepDegrees:Int, lineWidth:Int, clipX:Int, clipY:Int, clipWidth:Int, ..
			clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawArc(centerX, centerY, radius, startDegrees, sweepDegrees, lineWidth, clipX, clipY, clipWidth, clipHeight, color)
		Local elapsed:ULong = MonotonicMicroseconds() - start
		rasterUs :+ elapsed
		arcUs :+ elapsed
		calls :+ 1
	End Method

	Method DrawRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawRoundRect(x, y, width, height, radius, clipX, clipY, clipWidth, clipHeight, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method FillRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.FillRoundRect(x, y, width, height, radius, clipX, clipY, clipWidth, clipHeight, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method DrawLine(x0:Int, y0:Int, x1:Int, y1:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawLine(x0, y0, x1, y1, color)
		rasterUs :+ MonotonicMicroseconds() - start
		calls :+ 1
	End Method

	Method DrawPolyline(x:Int Ptr, y:Int Ptr, count:Int, offsetX:Int, offsetY:Int, ..
			clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff) Override
		Local start:ULong = MonotonicMicroseconds()
		backing.DrawPolyline(x, y, count, offsetX, offsetY, clipX, clipY, clipWidth, clipHeight, color)
		Local elapsed:ULong = MonotonicMicroseconds() - start
		rasterUs :+ elapsed
		polylineUs :+ elapsed
		calls :+ 1
	End Method
End Type

Type TProfileUI Extends TScanoutStripUI
	Field sceneUs:ULong, paintUs:ULong, clipUs:ULong
	Field scenes:Int, visits:Int, draws:Int

	Method DrawScene(context:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int) Override
		Local start:ULong = MonotonicMicroseconds()
		Super.DrawScene(context, x, y, width, height)
		sceneUs :+ MonotonicMicroseconds() - start
		scenes :+ 1
	End Method

	' Timed equivalent of TUIContext._DrawWidget, preserving painter order.
	Method _DrawWidget(widget:TUIWidget, clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int) Override
		visits :+ 1
		Local start:ULong = MonotonicMicroseconds()
		Local hit:Int = widget And widget.Visible() And _Intersects(widget, clipX, clipY, clipWidth, clipHeight)
		clipUs :+ MonotonicMicroseconds() - start
		If Not hit Then Return
		draws :+ 1
		start = MonotonicMicroseconds()
		widget.Draw(graphics)
		paintUs :+ MonotonicMicroseconds() - start
		start = MonotonicMicroseconds()
		If widget.ClipsChildren() Then
			Local childX:Int = Max(clipX, widget.X())
			Local childY:Int = Max(clipY, widget.Y())
			Local childX1:Int = Min(clipX + clipWidth, widget.X() + widget.Width())
			Local childY1:Int = Min(clipY + clipHeight, widget.Y() + widget.Height())
			If childX < childX1 And childY < childY1 Then
				graphics.PushState()
				graphics.SetViewport(childX, childY, childX1 - childX, childY1 - childY)
				clipUs :+ MonotonicMicroseconds() - start
				For Local child:TUIWidget = EachIn widget.uiChildren
					_DrawWidget(child, childX, childY, childX1 - childX, childY1 - childY)
				Next
				start = MonotonicMicroseconds()
				graphics.PopState()
			End If
			clipUs :+ MonotonicMicroseconds() - start
		Else
			clipUs :+ MonotonicMicroseconds() - start
			For Local child:TUIWidget = EachIn widget.uiChildren
				_DrawWidget(child, clipX, clipY, clipWidth, clipHeight)
			Next
		End If
		start = MonotonicMicroseconds()
		widget.DrawOverlay(graphics)
		If widget = focusedWidget Then _DrawFocus(widget)
		paintUs :+ MonotonicMicroseconds() - start
	End Method
End Type

Type TDashboardProbe Extends TScanoutProbe
	Field raster:TProfileRaster
	Field ui:TProfileUI

	Method Wrap:TDisplayBuffer(frame:TDisplayBuffer) Override
		raster = New TProfileRaster
		raster.backing = frame
		Return raster
	End Method

	Method CreateUI:TScanoutStripUI() Override
		ui = New TProfileUI
		Return ui
	End Method

	Method Reset() Override
		ui.sceneUs = 0
		ui.paintUs = 0
		ui.clipUs = 0
		ui.scenes = 0
		ui.visits = 0
		ui.draws = 0
		raster.rasterUs = 0
		raster.clearUs = 0
		raster.arcUs = 0
		raster.glyphUs = 0
		raster.polylineUs = 0
		raster.calls = 0
	End Method

	Method Report:String() Override
		Return ",scenes=" + ui.scenes + ",visits=" + ui.visits + ",draws=" + ui.draws + ..
			",scene_us=" + ui.sceneUs + ",paint_us=" + ui.paintUs + ",clip_us=" + ui.clipUs + ..
			",raster_us=" + raster.rasterUs + ",clear_us=" + raster.clearUs + ",raster_calls=" + raster.calls + ..
			",arc_us=" + raster.arcUs + ",glyph_us=" + raster.glyphUs + ",polyline_us=" + raster.polylineUs
	End Method
End Type

Delay 3000
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[UIFrameBenchmarkCaseCount * UIFrameBenchmarkSamples]
Local damage:Long[] = New Long[hashes.Length]
Local heights:Int[] = [0, 24, 48, 96]
For Local pass:Int = 0 To 3
	For Local i:Int = 0 Until heights.Length
		Local probe:TDashboardProbe
		If pass Mod 2 Then probe = New TDashboardProbe
		Run(panel, heights[i], pass * heights.Length + i, hashes, damage, probe, True, (pass / 2) * 4096)
		CollectObjects()
	Next
Next
Print "KORVO,done"
While True
	Delay 1000
Wend
