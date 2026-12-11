' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.Graphics2D.Commands
?embedded
Import Embedded.Graphics2D.Partial
Import Embedded.Graphics2D.Sprite

Private
Const CmdRect:Int = 0, CmdSprite:Int = 1, CmdLine:Int = 2, CmdArc:Int = 3, CmdText:Int = 4

Type TSceneCommand
	Field kind:Int
	Field sheet:TEmbeddedSpriteSheet
	Field text:String
	Field antialias:Int
	Field font:TBitmapFont
	Field viewX:Int, viewY:Int, viewW:Int, viewH:Int, angle:Int
	Field clipX:Int, clipY:Int, clipW:Int, clipH:Int
	Field lineEndX:Int, lineEndY:Int
	Field radius:Int, startDegrees:Int, sweepDegrees:Int, lineWidth:Int
	Field scale:Int
	Field frame:Int
	Field x:Int, y:Int
	Field left:Int, top:Int, width:Int, height:Int
	Field color:UInt, endColor:UInt
	Field flags:Int, opacity:Int, key:UInt
End Type

Public
Rem
bbdoc: A bounded painter-ordered list of drawing commands in root logical coordinates.
about: Allocate once. Appending snapshots the supplied drawing parameters and retains the sprite sheet.
AddLine(), AddArc() and AddText() take coordinates relative to the recording
context and capture its colour, origin, effective viewport and composed view.
Replay on a root context at drawing rotation zero with one free view-stack slot.
External image and font bytes must remain valid and stable throughout replay.
End Rem
Type TEmbeddedDrawList Implements IEmbedded2DScene, IEmbedded2DClippedScene
	Private
	Field commands:TSceneCommand[]
	Field used:Int
	Field replay:TSceneCommand[]
	Field covers:TSceneCommand[]
	Field preparedUsed:Int = -1
	Field replayStart:Int

	Public
	Rem
	bbdoc: Creates a fixed-capacity list with optional opaque rectangle culling.
	about: A positive coverCapacity reserves a replay table and a bounded set of later solid rectangles.
	End Rem
	Function Create:TEmbeddedDrawList(capacity:Int, coverCapacity:Int = 0)
		If capacity < 1 Or coverCapacity < 0 Then Return Null
		Local list:TEmbeddedDrawList = New TEmbeddedDrawList
		list.commands = New TSceneCommand[capacity]
		If coverCapacity Then
			list.replay = New TSceneCommand[capacity]
			list.covers = New TSceneCommand[Min(coverCapacity, capacity)]
		End If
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
			commands[i].text = ""
			commands[i].font = Null
		Next
		used = 0
		preparedUsed = -1
	End Method

	Rem
	bbdoc: Appends a solid rectangle. False leaves the list unchanged.
	End Rem
	Method AddRect:Int(x:Int, y:Int, width:Int, height:Int, color:UInt)
		If used = commands.Length Or width <= 0 Or height <= 0 Then Return False
		Local cmd:TSceneCommand = commands[used]
		cmd.kind = CmdRect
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
		cmd.kind = CmdSprite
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

	Rem
	bbdoc: Records a line with the context's current colour, origin, view and viewport.
	End Rem
	Method AddLine:Int(g:TEmbedded2DContext, x0:Int, y0:Int, x1:Int, y1:Int)
		Local cmd:TSceneCommand = Capture(g, CmdLine, x0, y0)
		If Not cmd Then Return False
		cmd.lineEndX = x1 + g.OriginX()
		cmd.lineEndY = y1 + g.OriginY()
		SetBounds(cmd, g, Min(cmd.x, cmd.lineEndX), Min(cmd.y, cmd.lineEndY), Max(cmd.x, cmd.lineEndX), Max(cmd.y, cmd.lineEndY))
		Return True
	End Method

	Rem
	bbdoc: Records a clockwise arc with DrawArc coordinates, signed sweep and inward width.
	End Rem
	Method AddArc:Int(g:TEmbedded2DContext, x:Int, y:Int, radius:Int, startDegrees:Int, sweepDegrees:Int, lineWidth:Int = 1)
		If radius <= 0 Or sweepDegrees = 0 Or lineWidth <= 0 Then Return False
		Local cmd:TSceneCommand = Capture(g, CmdArc, x, y)
		If Not cmd Then Return False
		cmd.radius = radius
		cmd.startDegrees = startDegrees
		cmd.sweepDegrees = sweepDegrees
		cmd.lineWidth = lineWidth
		SetBounds(cmd, g, Long(cmd.x) - radius, Long(cmd.y) - radius, Long(cmd.x) + radius, Long(cmd.y) + radius)
		Return True
	End Method

	Rem
	bbdoc: Records bitmap text and retains the string and current font until Clear().
	about: External bytes wrapped by the font must remain valid throughout replay.
	End Rem
	Method AddText:Int(g:TEmbedded2DContext, text:String, x:Int, y:Int, scale:Int = 1)
		If Not g Or Not g.Font() Or scale < 1 Then Return False
		Local cmd:TSceneCommand = Capture(g, CmdText, x, y)
		If Not cmd Then Return False
		cmd.font = g.Font()
		cmd.text = text
		cmd.scale = scale
		' Horizontal bearings may extend beyond the advance. Cull by the glyph rows.
		Local top:Int, bottom:Int
		cmd.font.TextRowBounds(text, top, bottom)
		SetBounds(cmd, g, cmd.clipX, Long(cmd.y) + Long(top) * scale, ..
			Long(cmd.clipX) + cmd.clipW - 1, Long(cmd.y) + Long(bottom) * scale - 1)
		Return True
	End Method

	Private
	Method Capture:TSceneCommand(g:TEmbedded2DContext, kind:Int, x:Int, y:Int)
		If used = commands.Length Or Not g Or Not g.RenderTarget() Then Return Null
		Local cmd:TSceneCommand = commands[used]
		cmd.kind = kind
		cmd.color = g.Color()
		cmd.antialias = g.Antialiasing()
		cmd.x = x + g.OriginX()
		cmd.y = y + g.OriginY()
		cmd.clipX = g.ViewportX()
		cmd.clipY = g.ViewportY()
		cmd.clipW = g.ViewportWidth()
		cmd.clipH = g.ViewportHeight()
		Local ox:Int = -g.OriginX(), oy:Int = -g.OriginY()
		Local x0:Int, y0:Int, x1:Int, y1:Int
		g.ViewToScreen(ox, oy, x0, y0)
		g.ViewToScreen(ox + 1, oy, x1, y1)
		If x1 > x0 Then
			cmd.angle = 0
		ElseIf y1 > y0 Then
			cmd.angle = 90
		ElseIf x1 < x0 Then
			cmd.angle = 180
		Else
			cmd.angle = 270
		End If
		g.ViewToScreen(ox + g.Width() - 1, oy + g.Height() - 1, x1, y1)
		cmd.viewX = Min(x0, x1)
		cmd.viewY = Min(y0, y1)
		cmd.viewW = Abs(x1 - x0) + 1
		cmd.viewH = Abs(y1 - y0) + 1
		used :+ 1
		Return cmd
	End Method

	Method SetBounds(cmd:TSceneCommand, g:TEmbedded2DContext, left:Long, top:Long, right:Long, bottom:Long)
		left = Max(left, Long(cmd.clipX))
		top = Max(top, Long(cmd.clipY))
		right = Min(right, Long(cmd.clipX) + cmd.clipW - 1)
		bottom = Min(bottom, Long(cmd.clipY) + cmd.clipH - 1)
		cmd.width = 0
		cmd.height = 0
		If left > right Or top > bottom Then Return
		Local x0:Int, y0:Int, x1:Int, y1:Int
		g.ViewToScreen(Int(left) - g.OriginX(), Int(top) - g.OriginY(), x0, y0)
		g.ViewToScreen(Int(right) - g.OriginX(), Int(bottom) - g.OriginY(), x1, y1)
		cmd.left = Min(x0, x1)
		cmd.top = Min(y0, y1)
		cmd.width = Abs(x1 - x0) + 1
		cmd.height = Abs(y1 - y0) + 1
	End Method

	Public
	Rem
	bbdoc: Prepares the painter-ordered replay table and returns its command count.
	about: DrawScene prepares it automatically after successful appends or Clear().
	Call this method after recording to pay the preparation cost before a timed frame.
	Count() always reports the original number recorded.
	End Rem
	Method PrepareReplay:Int()
		If Not covers Then Return used
		If preparedUsed = used Then Return used - replayStart
		Local coverCount:Int, nextCover:Int
		replayStart = used
		For Local i:Int = used - 1 To 0 Step -1
			Local cmd:TSceneCommand = commands[i]
			Local r:Long = Long(cmd.left) + cmd.width, b:Long = Long(cmd.top) + cmd.height
			Local hidden:Int
			For Local j:Int = 0 Until coverCount
				Local cover:TSceneCommand = covers[j]
				If cover.left <= cmd.left And cover.top <= cmd.top And ..
						Long(cover.left) + cover.width >= r And Long(cover.top) + cover.height >= b Then
					hidden = True
					Exit
				End If
			Next
			If hidden Then Continue
			replayStart :- 1
			replay[replayStart] = cmd
			' Solid fills cover their complete bounds. Gradients replay only the requested rows.
			' Reject overflowing raster endpoints as proof of coverage.
			If cmd.kind = CmdRect And cmd.color = cmd.endColor And r <= 2147483647 And b <= 2147483647 Then
				covers[nextCover] = cmd
				coverCount = Min(coverCount + 1, covers.Length)
				nextCover :+ 1
				If nextCover = covers.Length Then nextCover = 0
			End If
		Next
		preparedUsed = used
		Return used - replayStart
	End Method

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		Local right:Long = Long(x) + width
		Local bottom:Long = Long(y) + height
		Local active:TSceneCommand[] = commands
		Local first:Int
		If covers Then
			If preparedUsed <> used Then PrepareReplay()
			active = replay
			first = replayStart
		End If
		For Local i:Int = used - 1 To first Step -1
			Local cmd:TSceneCommand = active[i]
			If cmd.kind = CmdRect And cmd.left <= x And cmd.top <= y Then
				Local r:Long = Long(cmd.left) + cmd.width, b:Long = Long(cmd.top) + cmd.height
				If r >= right And b >= bottom And r <= 2147483647 And b <= 2147483647 Then
					first = i
					Exit
				End If
			End If
		Next
		g.SetOrigin(0, 0)
		For Local i:Int = first Until used
			Local cmd:TSceneCommand = active[i]
			If cmd.width = 0 Or cmd.height = 0 Or cmd.left >= right Or cmd.top >= bottom Or Long(cmd.left) + cmd.width <= x Or ..
					Long(cmd.top) + cmd.height <= y Then Continue
			g.SetColorValue(cmd.color)
			If cmd.kind >= CmdLine Then
				If Not g.BeginView(cmd.viewX, cmd.viewY, cmd.viewW, cmd.viewH, cmd.angle) Then RuntimeError "Retained command needs one available view slot"
				g.SetAntialiasing(cmd.antialias)
				g.SetViewport(cmd.clipX, cmd.clipY, cmd.clipW, cmd.clipH)
				Select cmd.kind
					Case CmdLine
						g.DrawLine(cmd.x, cmd.y, cmd.lineEndX, cmd.lineEndY)
					Case CmdArc
						g.DrawArc(cmd.x, cmd.y, cmd.radius, cmd.startDegrees, cmd.sweepDegrees, cmd.lineWidth)
					Case CmdText
						g.SetFont(cmd.font)
						g.DrawText(cmd.text, cmd.x, cmd.y, cmd.scale)
				End Select
				g.EndView()
			ElseIf cmd.kind = CmdSprite Then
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
