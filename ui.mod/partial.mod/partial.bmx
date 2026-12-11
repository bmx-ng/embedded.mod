' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib

SuperStrict
Module Embedded.UI.Partial
?embedded
Import Embedded.UI
Import Embedded.Graphics2D.Partial

Public
Type TPartialUIContext Extends TUIContext Implements IEmbedded2DScene
	Private
	Field partialRenderer:TPartial2DRenderer

	Public
	Rem
	bbdoc: Creates a retained UI using one reusable strip. Call Present to draw and submit damage.
	about: The frame field is a logical raster adapter with no persistent pixel storage.
	Set adaptive to True to pack narrow damage into taller tiles. rows still sets
	the full-width allocation budget. Adaptive submission uses one synchronous
	buffer; requesting two returns Null.
	End Rem
	Function CreatePartial:TUIContext(display:TDisplay, rows:Int, theme:TUITheme = Null, buffers:Int = 1, adaptive:Int = False)
		If adaptive Then
			If buffers <> 1 Then Return Null
			Return CreateWithRenderer(TPartial2DRenderer.CreateAdaptive(display, rows), theme)
		End If
		Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(display, rows, buffers)
		Return CreateWithRenderer(renderer, theme)
	End Function

	Rem
	bbdoc: Creates an adaptive retained UI using caller-owned scratch pixel memory.
	about: Keep the allocation valid throughout the context's lifetime. bytes is
	the exact capacity. Damage is submitted synchronously by Present().
	End Rem
	Function CreateWithWorkspace:TUIContext(display:TDisplay, pixels:Byte Ptr, bytes:Int, theme:TUITheme = Null)
		Return CreateWithRenderer(TPartial2DRenderer.CreateWithWorkspace(display, pixels, bytes), theme)
	End Function

	Rem
	bbdoc: Creates a retained UI over an existing partial renderer.
	End Rem
	Function CreateWithRenderer:TUIContext(renderer:TPartial2DRenderer, theme:TUITheme = Null)
		If Not renderer Then Return Null
		Local result:TPartialUIContext = New TPartialUIContext
		result.InitializePartial(renderer, theme)
		Return result
	End Function

	Rem
	bbdoc: Initializes a new partial UI context or subclass with a non-null partial renderer.
	End Rem
	Method InitializePartial(renderer:TPartial2DRenderer, theme:TUITheme = Null)
		partialRenderer = renderer
		Initialize(renderer.Graphics(), renderer.Graphics().Display(), theme)
		graphics.SetDirtyTracking(False)
	End Method

	Method Render:Int() Override
		Return False
	End Method

	Method SubmitDamage:Int() Override
		If layoutPending Then Layout()
		For Local index:Int = 0 Until invalidCount
			Local result:Int = partialRenderer.PresentRegion(Self, invalidX0[index], invalidY0[index], ..
				invalidX1[index] - invalidX0[index], invalidY1[index] - invalidY0[index])
			If result <= 0 Then Return result
		Next
		invalidCount = 0
		Return True
	End Method
End Type

?
