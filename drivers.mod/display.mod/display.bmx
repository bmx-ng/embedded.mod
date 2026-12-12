' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib

SuperStrict

Rem
bbdoc: Portable pixel buffers and display presentation contracts.
about: Display drivers accept caller-owned raster buffers and synchronously copy
the requested region before returning. This keeps rendering independent from
the display controller and provides a small adapter boundary for graphics
engines such as LVGL.
End Rem
Module Embedded.Drivers.Display
?embedded

ModuleInfo "Version: 0.1"
ModuleInfo "License: zlib/libpng"

Import "native/embedded_display_raster.c"
Import "native/coverage.c"

Private

Extern "C"
	Function _CoverageLine(p:Byte Ptr, stride:Int, fmt:Int, color:UInt, l:Int,t:Int,r:Int,b:Int,x0:Int,y0:Int,x1:Int,y1:Int) = "bmx_coverage_line"
	Function _CoverageArc(p:Byte Ptr, stride:Int, fmt:Int, color:UInt, l:Int,t:Int,r:Int,b:Int,cx:Int,cy:Int,radius:Int,start:Int,sweep:Int,width:Int) = "bmx_coverage_arc"
	Function _CoverageMask(p:Byte Ptr, stride:Int, fmt:Int, color:UInt, mask:Byte Ptr, pitch:Int, bits:Int, scale:Int, x:Int, y:Int, left:Int, top:Int, right:Int, bottom:Int) = "bmx_coverage_mask"
	Function _DisplayFillMono1(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, x:Int, y:Int, width:Int, height:Int, color:UInt) = ..
		"bmx_embedded_display_fill_mono1"
	Function _DisplayFillRGB565(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x:Int, y:Int, width:Int, height:Int, color:UInt) = ..
		"bmx_embedded_display_fill_ordered_rgb565"
	Function _DisplayDrawLine(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x0:Int, y0:Int, x1:Int, y1:Int, color:UInt) = ..
		"bmx_embedded_display_draw_line"
	Function _DisplayDrawPolyline(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x:Int Ptr, y:Int Ptr, count:Int, offsetX:Int, ..
		offsetY:Int, clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt) = ..
		"bmx_embedded_display_draw_polyline"
	Function _DisplayDrawRect(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x:Int, y:Int, width:Int, height:Int, color:UInt) = ..
		"bmx_embedded_display_draw_rect"
	Function _DisplayDrawMono1Mask(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, mask:Byte Ptr, maskStride:Int, maskWidth:Int, ..
		maskHeight:Int, x:Int, y:Int, scale:Int, clipX:Int, clipY:Int, clipWidth:Int, ..
		clipHeight:Int, color:UInt) = "bmx_embedded_display_draw_mono1_mask"
	Function _DisplayDrawCircle(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, centerX:Int, centerY:Int, radius:Int, clipX:Int, ..
		clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt) = ..
		"bmx_embedded_display_draw_circle"
	Function _DisplayFillCircle(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, centerX:Int, centerY:Int, radius:Int, clipX:Int, ..
		clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt) = ..
		"bmx_embedded_display_fill_circle"
	Function _DisplayDrawArc(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, centerX:Int, centerY:Int, radius:Int, ..
		startDegrees:Int, sweepDegrees:Int, lineWidth:Int, clipX:Int, clipY:Int, ..
		clipWidth:Int, clipHeight:Int, color:UInt, cache:Int Ptr, cacheWords:Int) = "bmx_embedded_display_draw_arc_with_cache"
	Function _DisplayDrawRoundRect(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x:Int, y:Int, width:Int, height:Int, radius:Int, ..
		clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt) = ..
		"bmx_embedded_display_draw_round_rect"
	Function _DisplayFillRoundRect(pixels:Byte Ptr, stride:Int, bufferWidth:Int, ..
		bufferHeight:Int, format:Int, x:Int, y:Int, width:Int, height:Int, radius:Int, ..
		clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt) = ..
		"bmx_embedded_display_fill_round_rect"
End Extern

Public

Rem
bbdoc: One bit per pixel, rows stored top-to-bottom and most-significant bit first.
End Rem
Const DisplayPixelFormatMono1:Int = 1

Rem
bbdoc: 16-bit RGB565 pixels stored least-significant byte first.
End Rem
Const DisplayPixelFormatRGB565:Int = 2

Rem
bbdoc: 24-bit pixels stored as red, green, then blue bytes.
End Rem
Const DisplayPixelFormatRGB888:Int = 3

Rem
bbdoc: RGB565 raster pixels stored most-significant byte first for direct display transfers.
End Rem
Const DisplayPixelFormatRGB565BE:Int = 4

Rem
bbdoc: A generic display operation failure.
End Rem
Const DisplayErrorGeneric:Int = -1

Rem
bbdoc: The display does not accept the requested pixel format.
End Rem
Const DisplayErrorUnsupportedFormat:Int = -2

Rem
bbdoc: One or more display operation arguments are invalid.
End Rem
Const DisplayErrorInvalidArgument:Int = -5

Rem
bbdoc: The display does not implement this optional presentation operation.
End Rem
Const DisplayErrorUnsupportedOperation:Int = -6

Rem
bbdoc: The display accepts presentation rectangles smaller than the complete frame.
End Rem
Const DisplayCapabilityPartialPresent:Int = 1

Rem
bbdoc: Drawing storage is scanned directly by the display and may require synchronization.
End Rem
Const DisplayCapabilityLiveFramebuffer:Int = 2

Rem
bbdoc: The display exposes a vertical synchronization boundary.
End Rem
Const DisplayCapabilityVSync:Int = 4

Rem
bbdoc: Presentation exchanges a render buffer with a separately scanned buffer.
End Rem
Const DisplayCapabilityBufferSwap:Int = 8

Rem
bbdoc: The display can discard render-buffer contents after complete presentation.
End Rem
Const DisplayCapabilityDiscardPresent:Int = 16

Rem
bbdoc: Large solid fills may be handled by a target-specific hardware engine.
End Rem
Const DisplayCapabilityAcceleratedFill:Int = 32

Rem
bbdoc: Compatible image copies and scaling may use a target-specific hardware engine.
End Rem
Const DisplayCapabilityAcceleratedBlit:Int = 64

Rem
bbdoc: Accepts a region-sized raster whose first pixel maps to a destination rectangle.
about: Query this before allocating a partial draw buffer. Presentation is
synchronous, so the caller may reuse the source after the call returns.
End Rem
Const DisplayCapabilityLocalPresent:Int = 128

Rem
bbdoc: Accepts one in-flight local submission through BeginLocalRegion and FinishLocalRegion.
End Rem
Const DisplayCapabilityQueuedLocalPresent:Int = 256

Rem
bbdoc: Uses the display's unrotated native orientation.
End Rem
Const DisplayOrientation0:Int = 0

Rem
bbdoc: Rotates the logical display orientation 90 degrees clockwise.
End Rem
Const DisplayOrientation90:Int = 90

Rem
bbdoc: Rotates the logical display orientation 180 degrees clockwise.
End Rem
Const DisplayOrientation180:Int = 180

Rem
bbdoc: Rotates the logical display orientation 270 degrees clockwise.
End Rem
Const DisplayOrientation270:Int = 270

Rem
bbdoc: Normalizes a supported clockwise display orientation, or returns -1.
param: An orientation in degrees; values outside one turn are wrapped.
returns: One of the DisplayOrientation constants, or -1 when the wrapped angle is not a quarter-turn.
End Rem
Function NormalizeDisplayOrientation:Int(degrees:Int)
	degrees :Mod 360
	If degrees < 0 Then degrees :+ 360
	If degrees = DisplayOrientation0 Or degrees = DisplayOrientation90 Or ..
			degrees = DisplayOrientation180 Or degrees = DisplayOrientation270 Then Return degrees
	Return -1
End Function

Rem
bbdoc: Returns the number of bits used by one pixel, or zero for an unknown format.
param: A DisplayPixelFormat value.
returns: The number of bits per pixel, or zero when the format is unknown.
End Rem
Function DisplayPixelFormatBits:Int(format:Int)
	Select format
		Case DisplayPixelFormatMono1
			Return 1
		Case DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE
			Return 16
		Case DisplayPixelFormatRGB888
			Return 24
	End Select

	Return 0
End Function

Rem
bbdoc: Returns the minimum byte stride for a raster row.
param: The raster width in pixels.
param: A DisplayPixelFormat value.
returns: The minimum number of bytes per row, or zero for invalid dimensions or an unknown format.
End Rem
Function DisplayMinimumStride:Int(width:Int, format:Int)
	If width <= 0 Then
		Return 0
	End If

	Select format
		Case DisplayPixelFormatMono1
			Return ((width - 1) Shr 3) + 1
		Case DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE
			If width > $7fffffff / 2 Then Return 0
			Return width * 2
		Case DisplayPixelFormatRGB888
			If width > $7fffffff / 3 Then Return 0
			Return width * 3
	End Select

	Return 0
End Function

Rem
bbdoc: A compact, caller-owned raster buffer.
about: Mono buffers use horizontal, MSB-first rows. RGB colors supplied to
Clear, SetPixel, and drawing methods use $RRGGBB; Mono treats zero as off and
any non-zero value as on.
End Rem
Type TDisplayBuffer
	Private
	Field bufferWidth:Int
	Field bufferHeight:Int
	Field bufferStride:Int
	Field bufferFormat:Int
	Field storage:Byte[]
	Field externalStorage:Byte Ptr
	Field externalScratchBytes:Int
	Field bufferSize:Int
	Field arcGeometry:Int[]

	Public
	Rem
	bbdoc: Creates a managed raster buffer using the minimum stride for its format.
	param: The buffer width in pixels.
	param: The buffer height in pixels.
	param: A DisplayPixelFormat value.
	returns: A new zero-filled buffer, or Null when the dimensions or format are invalid.
	End Rem
	Function Create:TDisplayBuffer(width:Int, height:Int, format:Int)
		Local stride:Int = DisplayMinimumStride(width, format)
		If stride <= 0 Or height <= 0 Then
			Return Null
		End If

		Local result:TDisplayBuffer = New TDisplayBuffer
		result.bufferWidth = width
		result.bufferHeight = height
		result.bufferStride = stride
		result.bufferFormat = format
		result.bufferSize = stride * height
		result.storage = New Byte[result.bufferSize]
		Return result
	End Function

	Rem
	bbdoc: Wraps a caller-owned raster without allocating its pixel storage.
	param: The buffer width in pixels.
	param: The buffer height in pixels.
	param: A DisplayPixelFormat value.
	param: A pointer to the first byte of caller-owned pixel storage.
	param: The number of bytes between rows, or zero to use the minimum stride.
	returns: A buffer view, or Null when the arguments are invalid.
	about: The memory must remain valid for the lifetime of the buffer. Bytes returns
	Null for an external raster; use Pixels and Size for storage-independent access.
	End Rem
	Function CreateExternal:TDisplayBuffer(width:Int, height:Int, format:Int, pixels:Byte Ptr, stride:Int = 0)
		Local minimumStride:Int = DisplayMinimumStride(width, format)
		If minimumStride <= 0 Or height <= 0 Or pixels = Null Then Return Null
		If stride = 0 Then stride = minimumStride
		If stride < minimumStride Then Return Null
		Local size:Long = Long(stride) * Long(height)
		If size <= 0 Or size > $7fffffff Then Return Null

		Local result:TDisplayBuffer = New TDisplayBuffer
		result.bufferWidth = width
		result.bufferHeight = height
		result.bufferStride = stride
		result.bufferFormat = format
		result.externalStorage = pixels
		result.bufferSize = Int(size)
		Return result
	End Function

	Rem
	bbdoc: Wraps a fixed external allocation that may be reshaped with SetPackedLayout.
	about: The pointer must remain valid for the buffer's lifetime. Capacity is
	in bytes; every packed layout is checked against it. Scratch views cannot
	be retargeted. Ordinary CreateExternal views retain their fixed layout.
	End Rem
	Function CreateExternalScratch:TDisplayBuffer(width:Int, height:Int, format:Int, pixels:Byte Ptr, capacity:Int)
		Local stride:Int = DisplayMinimumStride(width, format)
		If stride <= 0 Or height <= 0 Or Long(stride) * height > capacity Then Return Null
		Local scratch:TDisplayBuffer = CreateExternal(width, height, format, pixels, stride)
		If scratch Then scratch.externalScratchBytes = capacity
		Return scratch
	End Function

	Rem
	bbdoc: Returns the physical raster width in pixels.
	returns: The buffer width.
	End Rem
	Method Width:Int()
		Return bufferWidth
	End Method

	Rem
	bbdoc: Returns the physical raster height in pixels.
	returns: The buffer height.
	End Rem
	Method Height:Int()
		Return bufferHeight
	End Method

	Rem
	bbdoc: Returns the distance in bytes between adjacent raster rows.
	returns: The row stride.
	End Rem
	Method Stride:Int()
		Return bufferStride
	End Method

	Rem
	bbdoc: Returns the raster pixel format.
	returns: A DisplayPixelFormat value.
	End Rem
	Method Format:Int()
		Return bufferFormat
	End Method

	Rem
	bbdoc: Returns the total size of the raster storage in bytes.
	returns: The byte size including any row padding.
	End Rem
	Method Size:Int()
		Return bufferSize
	End Method

	Rem
	bbdoc: Returns the managed byte array owned by this buffer.
	returns: The managed storage, or Null when the buffer wraps external memory.
	End Rem
	Method Bytes:Byte[]()
		Return storage
	End Method

	Rem
	bbdoc: Returns a pointer to the first byte of raster storage.
	returns: The pixel pointer, or Null when no storage is available.
	End Rem
	Method Pixels:Byte Ptr()
		If externalStorage Then Return externalStorage
		If storage.length = 0 Then
			Return Null
		End If

		Return Varptr storage[0]
	End Method

	Rem
	bbdoc: Returns the raster backing a translated window of this buffer.
	about: (left, top) locates the raster's pixel (0, 0) in this buffer.
	Callers must intersect the raster bounds with their clip and check Pixels()
	before direct access. Ordinary buffers expose themselves at the origin.
	End Rem
	Method RasterWindow:TDisplayBuffer(left:Int Var, top:Int Var)
		left = 0
		top = 0
		Return Self
	End Method

	Rem
	bbdoc: Changes the row layout of managed or explicitly bounded external scratch storage without reallocating it.
	about: The dimensions must fit in the original storage capacity. This reinterprets
	existing bytes. Redraw after changing layout. Complete pending transfers
	before changing a buffer used for DMA.
	End Rem
	Method SetPackedLayout:Int(width:Int, height:Int)
		If width <= 0 Or height <= 0 Then Return False
		Local bits:Int = DisplayPixelFormatBits(bufferFormat)
		Local stride:Long = (Long(width) * bits + 7) / 8
		If stride <= 0 Or stride > Max(storage.Length, externalScratchBytes) / height Then Return False
		bufferWidth = width
		bufferHeight = height
		bufferStride = Int(stride)
		bufferSize = bufferStride * height
		Return True
	End Method

	Rem
	bbdoc: Retargets a buffer created by CreateExternal to equally sized storage.
	param: A pointer to replacement storage with the same size and layout.
	returns: True when the external buffer was retargeted successfully.
	about: This supports driver-owned buffer exchange while keeping the
	TDisplayBuffer identity stable for renderers. Managed buffers cannot be
	retargeted.
	End Rem
	Method RetargetExternal:Int(pixels:Byte Ptr)
		If storage.length Or externalScratchBytes Or Not externalStorage Or Not pixels Then Return False
		externalStorage = pixels
		Return True
	End Method

	Rem
	bbdoc: Fills the complete raster with one color.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method Clear(color:UInt = 0)
		Local pixels:Byte Ptr = Pixels()
		If Not pixels Then Return
		If bufferFormat = DisplayPixelFormatMono1 Then
			Local value:Byte
			If color Then
				value = $ff
			End If

			For Local index:Int = 0 Until bufferSize
				pixels[index] = value
			Next

			Return
		End If

		FillRect(0, 0, bufferWidth, bufferHeight, color)
	End Method

	Rem
	bbdoc: Writes one pixel, silently clipping coordinates outside the raster.
	param: The physical x coordinate.
	param: The physical y coordinate.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method SetPixel(x:Int, y:Int, color:UInt = $ffffff)
		If x < 0 Or y < 0 Or x >= bufferWidth Or y >= bufferHeight Then
			Return
		End If

		Local pixels:Byte Ptr = Pixels()
		If Not pixels Then Return
		Local offset:Int
		Select bufferFormat
			Case DisplayPixelFormatMono1
				offset = y * bufferStride + (x Shr 3)
				Local mask:Byte = Byte($80 Shr (x & 7))
				If color Then
					pixels[offset] :| mask
				Else
					pixels[offset] :& ~mask
				End If
			Case DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE
				offset = y * bufferStride + x * 2
				Local red:UInt = (color Shr 19) & $1f
				Local green:UInt = (color Shr 10) & $3f
				Local blue:UInt = (color Shr 3) & $1f
				Local rgb565:UInt = (red Shl 11) | (green Shl 5) | blue
				If bufferFormat = DisplayPixelFormatRGB565BE Then rgb565 = (rgb565 Shr 8) | (rgb565 Shl 8)
				pixels[offset] = Byte(rgb565)
				pixels[offset + 1] = Byte(rgb565 Shr 8)
			Case DisplayPixelFormatRGB888
				offset = y * bufferStride + x * 3
				pixels[offset] = Byte(color Shr 16)
				pixels[offset + 1] = Byte(color Shr 8)
				pixels[offset + 2] = Byte(color)
		End Select
	End Method

	Rem
	bbdoc: Reads one pixel as an $RRGGBB color.
	param: The physical x coordinate.
	param: The physical y coordinate.
	returns: The expanded pixel color, or zero when the coordinates or storage are invalid.
	End Rem
	Method Pixel:UInt(x:Int, y:Int)
		If x < 0 Or y < 0 Or x >= bufferWidth Or y >= bufferHeight Then
			Return 0
		End If

		Local pixels:Byte Ptr = Pixels()
		If Not pixels Then Return 0
		Local offset:Int
		Select bufferFormat
			Case DisplayPixelFormatMono1
				offset = y * bufferStride + (x Shr 3)
				Return (pixels[offset] & ($80 Shr (x & 7))) <> 0
			Case DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE
				offset = y * bufferStride + x * 2
				Local rgb565:UInt = UInt(pixels[offset]) | (UInt(pixels[offset + 1]) Shl 8)
				If bufferFormat = DisplayPixelFormatRGB565BE Then rgb565 = (rgb565 Shr 8) | (rgb565 Shl 8)
				Local red:UInt = (rgb565 Shr 11) & $1f
				Local green:UInt = (rgb565 Shr 5) & $3f
				Local blue:UInt = rgb565 & $1f
				Return ((red Shl 3) | (red Shr 2)) Shl 16 | ..
				((green Shl 2) | (green Shr 4)) Shl 8 | ..
				((blue Shl 3) | (blue Shr 2))
			Case DisplayPixelFormatRGB888
				offset = y * bufferStride + x * 3
				Return (UInt(pixels[offset]) Shl 16) | ..
					(UInt(pixels[offset + 1]) Shl 8) | UInt(pixels[offset + 2])
		End Select

		Return 0
	End Method

	Rem
	bbdoc: Fills a clipped physical raster rectangle.
	param: The left coordinate.
	param: The top coordinate.
	param: The rectangle width in pixels.
	param: The rectangle height in pixels.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method FillRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff)
		If width <= 0 Or height <= 0 Then
			Return
		End If

		Local x0:Int = x
		Local y0:Int = y
		Local x1:Int = x + width
		Local y1:Int = y + height
		If x0 < 0 Then
			x0 = 0
		End If

		If y0 < 0 Then
			y0 = 0
		End If

		If x1 > bufferWidth Then
			x1 = bufferWidth
		End If

		If y1 > bufferHeight Then
			y1 = bufferHeight
		End If
		If x0 >= x1 Or y0 >= y1 Then Return

		Local pixels:Byte Ptr = Pixels()
		If Not pixels Then Return
		Select bufferFormat
			Case DisplayPixelFormatMono1
				_DisplayFillMono1(pixels, bufferStride, bufferWidth, bufferHeight, ..
					x0, y0, x1 - x0, y1 - y0, color)
				Return
			Case DisplayPixelFormatRGB565, DisplayPixelFormatRGB565BE
				_DisplayFillRGB565(pixels, bufferStride, bufferWidth, bufferHeight, bufferFormat, ..
					x0, y0, x1 - x0, y1 - y0, color)
				Return
			Case DisplayPixelFormatRGB888
				Local red:Byte = Byte(color Shr 16)
				Local green:Byte = Byte(color Shr 8)
				Local blue:Byte = Byte(color)
				For Local py:Int = y0 Until y1
					Local offset:Int = py * bufferStride + x0 * 3
					For Local px:Int = x0 Until x1
						pixels[offset] = red
						pixels[offset + 1] = green
						pixels[offset + 2] = blue
						offset :+ 3
					Next
				Next
				Return
		End Select

		For Local py:Int = y0 Until y1
			For Local px:Int = x0 Until x1
				SetPixel(px, py, color)
			Next
		Next
	End Method

	Rem
	bbdoc: Draws the one-pixel outline of a clipped physical raster rectangle.
	param: The left coordinate.
	param: The top coordinate.
	param: The rectangle width in pixels.
	param: The rectangle height in pixels.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawRect(x:Int, y:Int, width:Int, height:Int, color:UInt = $ffffff)
		If width <= 0 Or height <= 0 Then
			Return
		End If
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayDrawRect(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, x, y, width, height, color)
	End Method

	Rem
	bbdoc: Draws the set pixels of a packed one-bit mask in a solid color.
	param: A pointer to top-to-bottom, most-significant-bit-first mask rows.
	param: The number of bytes between adjacent mask rows.
	param: The mask width in pixels.
	param: The mask height in pixels.
	param: The destination left coordinate.
	param: The destination top coordinate.
	param: A positive integer nearest-neighbour scale.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	about: Clear mask bits leave the destination unchanged. This compact primitive
	is suitable for bitmap glyphs, monochrome icons, and other transparent masks.
	End Rem
	Method DrawMono1Mask(mask:Byte Ptr, maskStride:Int, maskWidth:Int, maskHeight:Int, ..
			x:Int, y:Int, scale:Int, clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, ..
			color:UInt = $ffffff)
		If Not mask Or maskStride < (maskWidth + 7) / 8 Or maskWidth <= 0 Or ..
				maskHeight <= 0 Or scale <= 0 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayDrawMono1Mask(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, mask, maskStride, maskWidth, maskHeight, x, y, scale, clipX, clipY, ..
			clipX1 - clipX, clipY1 - clipY, color)
	End Method

	Method DrawCoverageLine(color:UInt, l:Int,t:Int,r:Int,b:Int,x0:Int,y0:Int,x1:Int,y1:Int)
		Local p:Byte Ptr = Pixels()
		If p Then _CoverageLine(p,Stride(),Format(),color,Max(l,0),Max(t,0),Min(r,Width()),Min(b,Height()),x0,y0,x1,y1)
	End Method

	Method DrawCoverageArc(color:UInt, l:Int,t:Int,r:Int,b:Int,cx:Int,cy:Int,radius:Int,start:Int,sweep:Int,width:Int)
		Local p:Byte Ptr = Pixels()
		If p And radius > 0 And width > 0 And sweep Then _CoverageArc(p,Stride(),Format(),color, ..
			Max(l,0),Max(t,0),Min(r,Width()),Min(b,Height()),cx,cy,radius,start,sweep,Min(width,radius))
	End Method

	Rem
	bbdoc: Draws MSB-first 2- or 4-bit glyph coverage, blended over the destination.
	End Rem
	Method DrawCoverageMask(mask:Byte Ptr, pitch:Int, w:Int, h:Int, bits:Int, x:Int, y:Int, scale:Int, ..
			left:Int, top:Int, right:Int, bottom:Int, color:UInt)
		If Not mask Or (bits <> 2 And bits <> 4) Or w <= 0 Or h <= 0 Or scale <= 0 Or pitch < (Long(w)*bits+7)/8 Then Return
		left = Max(Max(0,x),left)
		top = Max(Max(0,y),top)
		right = Int(Min(Long(Min(Width(),right)),Long(x)+Long(w)*scale))
		bottom = Int(Min(Long(Min(Height(),bottom)),Long(y)+Long(h)*scale))
		If left >= right Or top >= bottom Then Return
		Local p:Byte Ptr = Pixels()
		If p Then
			_CoverageMask(p, Stride(), Format(), color, mask, pitch, bits, scale, x, y, left, top, right, bottom)
			Return
		End If
		' Mapped views implement Pixel and SetPixel in logical coordinates.
		Local levels:Int = (1 Shl bits)-1
		For Local py:Int = top Until bottom
			Local row:Byte Ptr = mask + ((py-y)/scale)*pitch
			For Local px:Int = left Until right
				Local bit:Int = ((px-x)/scale)*bits
				Local level:Int = (row[bit/8] Shr (8-bits-(bit & 7))) & levels
				If Not level Then Continue
				If level = levels Or Format() = DisplayPixelFormatMono1 Then
					If level*2 >= levels Then SetPixel(px,py,color)
				Else
					Local dst:UInt = Pixel(px,py), mixed:UInt
					For Local shift:Int = 0 To 16 Step 8
						Local value:Int = (((color Shr shift) & 255)*level + ((dst Shr shift) & 255)*(levels-level) + levels/2)/levels
						mixed :| UInt(value) Shl shift
					Next
					SetPixel(px,py,mixed)
				End If
			Next
		Next
	End Method

	Rem
	bbdoc: Draws a clipped one-pixel circle outline using integer midpoint rasterisation.
	param: The centre x coordinate.
	param: The centre y coordinate.
	param: The non-negative radius in pixels.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff)
		If radius < 0 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayDrawCircle(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, centerX, centerY, radius, clipX, clipY, clipX1 - clipX, ..
			clipY1 - clipY, color)
	End Method

	Rem
	bbdoc: Draws a clipped filled circle using integer horizontal spans.
	param: The centre x coordinate.
	param: The centre y coordinate.
	param: The non-negative radius in pixels.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method FillCircle(centerX:Int, centerY:Int, radius:Int, clipX:Int, clipY:Int, ..
			clipWidth:Int, clipHeight:Int, color:UInt = $ffffff)
		If radius < 0 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayFillCircle(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, centerX, centerY, radius, clipX, clipY, clipX1 - clipX, ..
			clipY1 - clipY, color)
	End Method

	Rem
	bbdoc: Reserves a bounded geometry cache for repeated native arc draws on this raster.
	param: Payload budget in bytes, rounded down to whole Ints. Zero disables caching.
	about: Two slots hold center-relative vertices for the two most recently used
	eligible arc shapes. Changing color, center or clipping reuses the geometry.
	Shapes too large for a slot use ordinary arc rendering. Configure the backing
	raster (the strip for partial rendering) before drawing. By default no cache
	is allocated. Reconfiguring may allocate; drawing never grows the cache.
	End Rem
	Method SetArcCacheBudget(bytes:Int)
		Local words:Int = Max(0, bytes / 4)
		If arcGeometry And words = arcGeometry.Length Then Return
		If words Then
			arcGeometry = New Int[words]
		Else
			arcGeometry = Null
		End If
	End Method

	Rem
	bbdoc: Draws a clipped circular arc with a positive pixel width.
	param: The centre x coordinate.
	param: The centre y coordinate.
	param: The positive outer radius in pixels.
	param: The starting angle in clockwise screen degrees, where zero points right.
	param: The signed sweep angle in degrees.
	param: The arc width in pixels, drawn inward from the outer radius.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawArc(centerX:Int, centerY:Int, radius:Int, startDegrees:Int, ..
			sweepDegrees:Int, lineWidth:Int, clipX:Int, clipY:Int, clipWidth:Int, ..
			clipHeight:Int, color:UInt = $ffffff)
		If radius <= 0 Or sweepDegrees = 0 Or lineWidth <= 0 Or ..
				clipWidth <= 0 Or clipHeight <= 0 Then Return
		If lineWidth > radius Then lineWidth = radius
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If Not pixels Then Return
		Local cache:Int Ptr
		Local words:Int
		If arcGeometry Then
			cache = Varptr arcGeometry[0]
			words = arcGeometry.Length
		End If
		_DisplayDrawArc(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, centerX, centerY, radius, startDegrees, sweepDegrees, lineWidth, ..
			clipX, clipY, clipX1 - clipX, clipY1 - clipY, color, cache, words)
	End Method

	Rem
	bbdoc: Draws a clipped rounded-rectangle outline using integer corner rasterisation.
	param: The left coordinate.
	param: The top coordinate.
	param: The positive width in pixels.
	param: The positive height in pixels.
	param: The non-negative corner radius, clamped to half the shortest dimension.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff)
		If width <= 0 Or height <= 0 Or radius < 0 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayDrawRoundRect(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, x, y, width, height, radius, clipX, clipY, clipX1 - clipX, ..
			clipY1 - clipY, color)
	End Method

	Rem
	bbdoc: Draws a clipped filled rounded rectangle using integer horizontal spans.
	param: The left coordinate.
	param: The top coordinate.
	param: The positive width in pixels.
	param: The positive height in pixels.
	param: The non-negative corner radius, clamped to half the shortest dimension.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method FillRoundRect(x:Int, y:Int, width:Int, height:Int, radius:Int, clipX:Int, ..
			clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff)
		If width <= 0 Or height <= 0 Or radius < 0 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayFillRoundRect(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, x, y, width, height, radius, clipX, clipY, clipX1 - clipX, ..
			clipY1 - clipY, color)
	End Method

	Rem
	bbdoc: Draws a clipped one-pixel line including both endpoints.
	param: The starting x coordinate.
	param: The starting y coordinate.
	param: The ending x coordinate.
	param: The ending y coordinate.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawLine(x0:Int, y0:Int, x1:Int, y1:Int, color:UInt = $ffffff)
		If y0 = y1 Then
			If x0 > x1 Then
				Local swap:Int = x0
				x0 = x1
				x1 = swap
			End If
			FillRect(x0, y0, x1 - x0 + 1, 1, color)
			Return
		End If
		If x0 = x1 Then
			If y0 > y1 Then
				Local swap:Int = y0
				y0 = y1
				y1 = swap
			End If
			FillRect(x0, y0, 1, y1 - y0 + 1, color)
			Return
		End If
		Local pixels:Byte Ptr = Pixels()
		If pixels Then
			_DisplayDrawLine(pixels, bufferStride, bufferWidth, bufferHeight, bufferFormat, ..
				x0, y0, x1, y1, color)
		End If
	End Method

	Rem
	bbdoc: Draws connected clipped one-pixel line segments from caller-owned point arrays.
	param: Pointer to the first x coordinate.
	param: Pointer to the first y coordinate.
	param: Number of points; values below two draw nothing.
	param: Horizontal offset added to every point.
	param: Vertical offset added to every point.
	param: The clipping rectangle's left coordinate.
	param: The clipping rectangle's top coordinate.
	param: The clipping rectangle's width.
	param: The clipping rectangle's height.
	param: An $RRGGBB color; Mono1 treats zero as off and any non-zero value as on.
	End Rem
	Method DrawPolyline(x:Int Ptr, y:Int Ptr, count:Int, offsetX:Int, offsetY:Int, ..
			clipX:Int, clipY:Int, clipWidth:Int, clipHeight:Int, color:UInt = $ffffff)
		If Not x Or Not y Or count < 2 Or clipWidth <= 0 Or clipHeight <= 0 Then Return
		Local clipX1:Int = clipX + clipWidth
		Local clipY1:Int = clipY + clipHeight
		If clipX < 0 Then clipX = 0
		If clipY < 0 Then clipY = 0
		If clipX1 > bufferWidth Then clipX1 = bufferWidth
		If clipY1 > bufferHeight Then clipY1 = bufferHeight
		If clipX >= clipX1 Or clipY >= clipY1 Then Return
		Local pixels:Byte Ptr = Pixels()
		If pixels Then _DisplayDrawPolyline(pixels, bufferStride, bufferWidth, bufferHeight, ..
			bufferFormat, x, y, count, offsetX, offsetY, clipX, clipY, clipX1 - clipX, ..
			clipY1 - clipY, color)
	End Method
End Type

Rem
bbdoc: Base class for synchronous display presentation drivers.
about: PresentPixels takes a pointer to the complete raster origin. The dirty
rectangle selects the part which needs sending; implementations may expand it
to controller page or transfer boundaries. The caller retains the memory and
must keep it valid until the method returns.
End Rem
Type TDisplay Abstract
	Private
	Field configuredOrientation:Int

	Public
	Rem
	bbdoc: Returns the display's native physical width in pixels.
	returns: The physical width.
	End Rem
	Method Width:Int() Abstract

	Rem
	bbdoc: Returns the display's native physical height in pixels.
	returns: The physical height.
	End Rem
	Method Height:Int() Abstract

	Rem
	bbdoc: Returns the raster format preferred by this display driver.
	returns: A DisplayPixelFormat value.
	End Rem
	Method PreferredPixelFormat:Int() Abstract

	Rem
	bbdoc: Reports optional presentation behavior supported by this display.
	returns: A bitwise combination of DisplayCapability constants.
	about: Drivers which do not override this retain the original synchronous
	partial-presentation contract.
	End Rem
	Method Capabilities:Int()
		Return DisplayCapabilityPartialPresent
	End Method

	Rem
	bbdoc: Tests whether every requested display capability is available.
	param: A bitwise combination of DisplayCapability constants.
	returns: True when all requested capability bits are present.
	End Rem
	Method HasCapability:Int(capability:Int)
		Return (Capabilities() & capability) = capability
	End Method

	Rem
	bbdoc: Synchronously presents a rectangular region from a complete raster.
	param: A pointer to the first byte of the complete raster.
	param: The number of bytes between adjacent raster rows.
	param: A DisplayPixelFormat value describing the raster.
	param: The left edge of the region in physical display coordinates.
	param: The top edge of the region in physical display coordinates.
	param: The region width in pixels.
	param: The region height in pixels.
	returns: A positive value on success, or a DisplayError value on failure.
	about: The source pointer always addresses the full raster origin, not the
	first pixel of the requested region. The caller may reuse the memory after
	the method returns.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
	x:Int, y:Int, width:Int, height:Int) Abstract

	Rem
	bbdoc: True when a region-local source must include every column of each physical row.
	about: Partial renderers expand damage before replay so all neighbouring pixels are reconstructed.
	End Rem
	Method LocalRequiresFullRows:Int()
		Return False
	End Method

	Rem
	bbdoc: Physical row alignment for region-local presentation.
	about: Start on a multiple of this many rows. End on a multiple or at the
	display bottom. Reconstruct the entire aligned region before submission.
	End Rem
	Method LocalRowAlignment:Int()
		Return 1
	End Method

	Rem
	bbdoc: Synchronously presents a region-sized raster at a physical display position.
	param: Pointer to the first byte of the region raster, at local pixel (0, 0).
	param: Bytes between adjacent region rows; may exceed the minimum stride.
	param: A DisplayPixelFormat value describing the region raster.
	param: Physical left edge of the destination rectangle.
	param: Physical top edge of the destination rectangle.
	param: Width of the source and destination rectangle.
	param: Height of the source and destination rectangle.
	returns: A positive value on success, or a DisplayError value on failure.
	about: Unlike PresentPixels, the pointer is the region origin. The rectangle
	must fit entirely within the physical display. Drivers advertise support with
	DisplayCapabilityLocalPresent. Source memory can be reused on return.
	End Rem
	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int)
		Return DisplayErrorUnsupportedOperation
	End Method

	Rem
	bbdoc: Starts sending the upper-left width by height pixels of a local buffer.
	about: Single owner. Keep the buffer and any external storage alive and unchanged
	until FinishLocalRegion returns. Only one transfer may be outstanding. A failed
	begin leaves no new transfer outstanding. On failure the caller can redraw the region.
	End Rem
	Method BeginLocalRegion:Int(buffer:TDisplayBuffer, x:Int, y:Int, width:Int, height:Int)
		Return DisplayErrorUnsupportedOperation
	End Method

	Rem
	bbdoc: Waits for the outstanding submission and releases its source even on error.
	End Rem
	Method FinishLocalRegion:Int()
		Return DisplayErrorUnsupportedOperation
	End Method

	Rem
	bbdoc: Presents a region-sized buffer at a physical display position.
	param: Buffer whose width and height are exactly the destination size.
	param: Physical left edge of the destination rectangle.
	param: Physical top edge of the destination rectangle.
	returns: A positive value on success, or a DisplayError value on failure.
	End Rem
	Method PresentLocalRegion:Int(buffer:TDisplayBuffer, x:Int, y:Int)
		If Not buffer Or Not buffer.Pixels() Then Return DisplayErrorInvalidArgument
		Local width:Int = buffer.Width()
		Local height:Int = buffer.Height()
		If x < 0 Or y < 0 Or width <= 0 Or height <= 0 Or ..
				width > Width() - x Or height > Height() - y Then Return DisplayErrorInvalidArgument
		If Not HasCapability(DisplayCapabilityLocalPresent) Then Return DisplayErrorUnsupportedOperation
		Return PresentLocalPixels(buffer.Pixels(), buffer.Stride(), buffer.Format(), x, y, width, height)
	End Method

	Rem
	bbdoc: Can an exclusive owner defer preservation of this double-buffered raster?
	about: Only opt in when successful PresentDiscard retargets this exact buffer
	to the old scanout with identical geometry, pitch and format. The submitted
	pixels must stay readable and immutable until the next presentation or close.
	A failed discard must not release or retarget the buffer. Generic buffer swap
	and discard support alone do not guarantee these lifetimes.
	End Rem
	Method CanDeferPreservation:Int(buffer:TDisplayBuffer)
		Return False
	End Method

	Rem
	bbdoc: Presents a complete raster without requiring its contents to remain available for the next frame.
	param: A pointer to the first byte of the complete raster.
	param: The number of bytes between adjacent raster rows.
	param: A DisplayPixelFormat value describing the raster.
	returns: A positive value on success, or a DisplayError value on failure.
	about: Drivers without a discard path safely retain the normal PresentPixels
	behavior. Callers must completely redraw the buffer before presenting it again.
	End Rem
	Method PresentPixelsDiscard:Int(pixels:Byte Ptr, stride:Int, format:Int)
		Return PresentPixels(pixels, stride, format, 0, 0, Width(), Height())
	End Method

	Rem
	bbdoc: Enables or disables the physical display output.
	param: True to enable output, or False to disable it.
	returns: True on success, or False when the operation fails or is unsupported.
	End Rem
	Method SetEnabled:Int(enabled:Int) Abstract

	Rem
	bbdoc: Configures the clockwise orientation used as rotation zero by drawing and input APIs.
	param: The clockwise orientation in degrees.
	returns: True for a supported quarter-turn orientation.
	End Rem
	Method SetOrientation:Int(degrees:Int)
		Local normalized:Int = NormalizeDisplayOrientation(degrees)
		If normalized < 0 Then Return False
		configuredOrientation = normalized
		Return True
	End Method

	Rem
	bbdoc: Returns the configured clockwise display orientation.
	returns: One of the DisplayOrientation constants.
	End Rem
	Method Orientation:Int()
		Return configuredOrientation
	End Method

	Rem
	bbdoc: Returns the width visible to orientation-aware drawing APIs.
	returns: The oriented logical width in pixels.
	End Rem
	Method LogicalWidth:Int()
		If configuredOrientation = DisplayOrientation90 Or ..
				configuredOrientation = DisplayOrientation270 Then Return Height()
		Return Width()
	End Method

	Rem
	bbdoc: Returns the height visible to orientation-aware drawing APIs.
	returns: The oriented logical height in pixels.
	End Rem
	Method LogicalHeight:Int()
		If configuredOrientation = DisplayOrientation90 Or ..
				configuredOrientation = DisplayOrientation270 Then Return Width()
		Return Height()
	End Method

	Rem
	bbdoc: Creates a managed full-screen buffer in the preferred pixel format.
	returns: A new zero-filled buffer, or Null when allocation or configuration fails.
	End Rem
	Method CreateBuffer:TDisplayBuffer()
		Return TDisplayBuffer.Create(Width(), Height(), PreferredPixelFormat())
	End Method

	Rem
	bbdoc: Presents the complete display area from a buffer.
	param: A raster at least as large as the physical display.
	returns: A positive value on success, or a DisplayError value on failure.
	End Rem
	Method Present:Int(buffer:TDisplayBuffer)
		If Not buffer Then
			Return DisplayErrorInvalidArgument
		End If

		Return PresentRegion(buffer, 0, 0, Width(), Height())
	End Method

	Rem
	bbdoc: Presents a complete buffer whose contents may then be discarded.
	param: A raster at least as large as the physical display.
	returns: A positive value on success, or a DisplayError value on failure.
	about: The caller must redraw the complete buffer before its next presentation.
	End Rem
	Method PresentDiscard:Int(buffer:TDisplayBuffer)
		If Not buffer Or buffer.Width() < Width() Or buffer.Height() < Height() Then ..
			Return DisplayErrorInvalidArgument

		Return PresentPixelsDiscard(buffer.Pixels(), buffer.Stride(), buffer.Format())
	End Method

	Rem
	bbdoc: Presents one physical display rectangle from a complete buffer.
	param: A raster at least as large as the physical display.
	param: The left edge of the region.
	param: The top edge of the region.
	param: The region width in pixels.
	param: The region height in pixels.
	returns: A positive value on success, or a DisplayError value on failure.
	End Rem
	Method PresentRegion:Int(buffer:TDisplayBuffer, x:Int, y:Int, width:Int, height:Int)
		If Not buffer Or buffer.Width() < Width() Or buffer.Height() < Height() Then ..
			Return DisplayErrorInvalidArgument

		Return PresentPixels(buffer.Pixels(), buffer.Stride(), buffer.Format(), ..
		x, y, width, height)
	End Method

	Rem
	bbdoc: Presents several independent dirty rectangles from one raster.
	param: A raster at least as large as the physical display.
	param: A pointer to an array of left coordinates.
	param: A pointer to an array of top coordinates.
	param: A pointer to an array of rectangle widths.
	param: A pointer to an array of rectangle heights.
	param: The number of rectangles in each array.
	returns: A positive value on success, or a DisplayError value on failure.
	about: The default synchronous implementation submits each rectangle in order.
	Framebuffer-swap drivers should override this method so the complete list is
	presented as one frame. Rectangle arrays must each contain at least count items.
	End Rem
	Method PresentRegions:Int(buffer:TDisplayBuffer, x:Int Ptr, y:Int Ptr, ..
			width:Int Ptr, height:Int Ptr, count:Int)
		If Not buffer Or buffer.Width() < Width() Or buffer.Height() < Height() Or ..
				Not x Or Not y Or Not width Or Not height Or count <= 0 Then ..
			Return DisplayErrorInvalidArgument
		For Local index:Int = 0 Until count
			Local result:Int = PresentRegion(buffer, x[index], y[index], width[index], height[index])
			If result <= 0 Then Return result
		Next
		Return True
	End Method
End Type
?
