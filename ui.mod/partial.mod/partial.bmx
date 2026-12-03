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
	End Rem
	Function CreatePartial:TUIContext(display:TDisplay, rows:Int, theme:TUITheme = Null, buffers:Int = 1)
		Local renderer:TPartial2DRenderer = TPartial2DRenderer.Create(display, rows, buffers)
		Return CreateWithRenderer(renderer, theme)
	End Function

	Rem
	bbdoc: Creates a retained UI over an existing partial renderer.
	End Rem
	Function CreateWithRenderer:TUIContext(renderer:TPartial2DRenderer, theme:TUITheme = Null)
		If Not renderer Then Return Null
		Local result:TPartialUIContext = New TPartialUIContext
		result.partialRenderer = renderer
		result.Initialize(renderer.Graphics(), renderer.Graphics().Display(), theme)
		result.graphics.SetDirtyTracking(False)
		Return result
	End Function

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
