' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.Graphics2D.Commands
?embedded
Import Embedded.Graphics2D.Partial
Import Embedded.Graphics2D.Sprite

Private
Type TSceneCommand
	Field sheet:TEmbeddedSpriteSheet
	Field frame:Int
	Field x:Int, y:Int
	Field left:Int, top:Int, width:Int, height:Int
	Field color:UInt, endColor:UInt
	Field flags:Int, opacity:Int, key:UInt
End Type

Public
Rem
bbdoc: A bounded painter-ordered list of solid rectangles and sprite frames in root logical coordinates.
about: Allocate once. Appending snapshots the supplied drawing parameters and retains the sprite sheet.
External pixel storage wrapped by the sheet must remain valid and stable throughout replay.
End Rem
Type TEmbeddedDrawList Implements IEmbedded2DScene
	Private
	Field commands:TSceneCommand[]
	Field used:Int

	Public
	Function Create:TEmbeddedDrawList(capacity:Int)
		If capacity < 1 Then Return Null
		Local list:TEmbeddedDrawList = New TEmbeddedDrawList
		list.commands = New TSceneCommand[capacity]
		For Local i:Int = 0 Until capacity
			list.commands[i] = New TSceneCommand
		Next
		Return list
	End Function

	Method Count:Int()
		Return used
	End Method

	Method Clear()
		For Local i:Int = 0 Until used
			commands[i].sheet = Null
		Next
		used = 0
	End Method

	Rem
	bbdoc: Appends a solid rectangle. False leaves the list unchanged.
	End Rem
	Method AddRect:Int(x:Int, y:Int, width:Int, height:Int, color:UInt)
		If used = commands.Length Or width <= 0 Or height <= 0 Then Return False
		Local cmd:TSceneCommand = commands[used]
		cmd.left = x
		cmd.top = y
		cmd.width = width
		cmd.height = height
		cmd.color = color
		cmd.endColor = color
		used :+ 1
		Return True
	End Method

	Rem
	bbdoc: Appends an opaque vertical RGB gradient. The first and last rows use the endpoint colors.
	about: A one-row rectangle uses the first color. Interpolation precedes raster-format quantization.
	End Rem
	Method AddGradient:Int(x:Int, y:Int, width:Int, height:Int, firstColor:UInt, lastColor:UInt)
		If Not AddRect(x, y, width, height, firstColor) Then Return False
		commands[used - 1].endColor = lastColor
		Return True
	End Method

	Rem
	bbdoc: Appends a sprite with explicit tint, flip, opacity and key. False leaves the list unchanged.
	End Rem
	Method AddSprite:Int(sheet:TEmbeddedSpriteSheet, frame:Int, x:Int, y:Int, tint:UInt = $ffffff, ..
			flags:Int = 0, opacity:Int = 255, key:UInt = ImageColorKeyDisabled)
		If used = commands.Length Or Not sheet Then Return False
		Local cmd:TSceneCommand = commands[used]
		If Not sheet.FrameBounds(frame, x, y, cmd.left, cmd.top, cmd.width, cmd.height) Then Return False
		cmd.sheet = sheet
		cmd.frame = frame
		cmd.x = x
		cmd.y = y
		cmd.color = tint
		cmd.flags = flags
		cmd.opacity = opacity
		cmd.key = key
		used :+ 1
		Return True
	End Method

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		Local right:Long = Long(x) + width
		Local bottom:Long = Long(y) + height
		Local first:Int
		For Local i:Int = used - 1 To 0 Step -1
			Local cmd:TSceneCommand = commands[i]
			If Not cmd.sheet And cmd.left <= x And cmd.top <= y And ..
					Long(cmd.left) + cmd.width >= right And Long(cmd.top) + cmd.height >= bottom Then
				first = i
				Exit
			End If
		Next
		g.SetOrigin(0, 0)
		For Local i:Int = first Until used
			Local cmd:TSceneCommand = commands[i]
			If cmd.left >= right Or cmd.top >= bottom Or Long(cmd.left) + cmd.width <= x Or ..
					Long(cmd.top) + cmd.height <= y Then Continue
			g.SetColorValue(cmd.color)
			If cmd.sheet Then
				cmd.sheet.Draw(g, cmd.frame, cmd.x, cmd.y, cmd.flags, cmd.opacity, cmd.key)
			ElseIf cmd.color <> cmd.endColor And cmd.height > 1 Then
				Local span:Int = cmd.height - 1
				For Local row:Int = Max(cmd.top, y) Until Min(Long(cmd.top) + cmd.height, bottom)
					Local offset:Int = row - cmd.top
					g.SetColor(Channel(cmd.color Shr 16, cmd.endColor Shr 16, offset, span), ..
						Channel(cmd.color Shr 8, cmd.endColor Shr 8, offset, span), ..
						Channel(cmd.color, cmd.endColor, offset, span))
					g.FillRect(cmd.left, row, cmd.width, 1)
				Next
			Else
				g.FillRect(cmd.left, cmd.top, cmd.width, cmd.height)
			End If
		Next
	End Method
	Private
	Method Channel:Int(first:UInt, last:UInt, offset:Int, span:Int)
		Return Int((Long(first & 255) * (span - offset) + Long(last & 255) * offset + span / 2) / span)
	End Method
End Type
?
