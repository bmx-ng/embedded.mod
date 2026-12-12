' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.UI.Dashboard
?embedded
Import Embedded.UI

' Fixed-layout display widgets render inside a clipped local view.
Type TUIDashboardWidget Extends TUIWidget Abstract
	Method DefaultStyle:TUIStyle() Override
		If Context() Then Return Context().Theme().label
		Return Super.DefaultStyle()
	End Method

	Method _PaintStyle:TUIStyle()
		If uiStyle Then Return uiStyle
		Return DefaultStyle()
	End Method
End Type

Rem
bbdoc: Fixed-cell table. Storage is allocated once by Create, and editing a cell damages only its rectangle.
End Rem
Type TUITable Extends TUIDashboardWidget Final
	Private
	Field rows:Int, columns:Int, rowHeight:Int
	Field cells:String[], offsets:Int[], alignments:Int[]
	Field alarms:Int[]
	Field alarmColor:UInt = $ff8030, dividerColor:UInt = $808080

	Public
	Function Create:TUITable(rowCount:Int, widths:Int[], heightPerRow:Int)
		If Not widths Or Not widths.Length Or rowCount < 1 Or heightPerRow < 1 Then Return Null
		If Long(rowCount)*widths.Length > 65536 Or Long(rowCount)*heightPerRow > 65535 Then Return Null
		Local total:Long
		For Local w:Int = EachIn widths
			If w <= 0 Then Return Null
			total :+ w
		Next
		If total > 65535 Then Return Null
		Local t:TUITable = New TUITable
		t.rows = rowCount
		t.columns = widths.Length
		t.rowHeight = heightPerRow
		t.cells = New String[rowCount*t.columns]
		t.offsets = New Int[t.columns+1]
		t.alignments = New Int[t.columns]
		t.alarms = New Int[rowCount]
		For Local i:Int = 0 Until t.columns
			t.offsets[i+1] = t.offsets[i]+widths[i]
		Next
		t.SetSize(Int(total),rowCount*heightPerRow)
		Return t
	End Function

	Method SetCell:Int(row:Int, column:Int, value:String)
		If row < 0 Or row >= rows Or column < 0 Or column >= columns Then Return False
		Local index:Int = row*columns + column
		If cells[index] <> value Then
			cells[index] = value
			Local top:Int = Y()+row*rowHeight
			_InvalidateArea(X()+offsets[column],top,X()+offsets[column+1],top+rowHeight)
		End If
		Return True
	End Method

	Method SetAlignment(column:Int, alignment:Int)
		If column < 0 Or column >= columns Or alignment < TextAlignLeft Or alignment > TextAlignRight Then Return
		alignments[column] = alignment
		_InvalidateArea(X()+offsets[column],Y(),X()+offsets[column+1],Y()+Height())
	End Method

	Method SetRuleColors(divider:UInt, alarm:UInt)
		dividerColor = divider
		alarmColor = alarm
		_Invalidate()
	End Method

	Method SetAlarm(row:Int, active:Int)
		If row < 0 Or row >= rows Then Return
		active = active <> 0
		If alarms[row] = active Then Return
		alarms[row] = active
		Local top:Int = Y()+row*rowHeight
		_InvalidateArea(X(),top,X()+Min(3,offsets[columns]),top+rowHeight)
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not rows Or Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local style:TUIStyle = _PaintStyle()
		If style.backgroundVisible Then style.FillBackground(g,0,0,Width(),Height())
		Local lineHeight:Int
		If style.font Then
			g.SetFont(style.font)
			lineHeight = style.font.LineHeight()*style.fontScale
		End If
		Local right:Int = g.ViewportX()+g.ViewportWidth()
		Local last:Int = Min(rows,(g.ViewportY()+g.ViewportHeight()+rowHeight-1)/rowHeight)
		For Local r:Int = g.ViewportY()/rowHeight Until last
			Local top:Int = r*rowHeight
			g.SetColorValue(dividerColor)
			g.FillRect(0,top+rowHeight-1,offsets[columns],1)
			If alarms[r] Then
				g.SetColorValue(alarmColor)
				g.FillRect(0,top,Min(3,offsets[columns]),rowHeight)
			End If
			If Not lineHeight Then Continue
			g.SetColorValue(style.foreground)
			For Local c:Int = 0 Until columns
				If offsets[c] >= right Then Exit
				If offsets[c+1] <= g.ViewportX() Then Continue
				Local inner:Int = offsets[c+1]-offsets[c]-8
				If inner < 1 Or lineHeight >= rowHeight Then Continue
				If g.BeginView(offsets[c]+4,top,inner,rowHeight-1) Then
					g.DrawTextBox(cells[r*columns+c],0,(rowHeight-1-lineHeight)/2,inner,lineHeight,alignments[c],style.fontScale)
					g.EndView()
				End If
			Next
		Next
		g.EndView()
	End Method
End Type

Rem
bbdoc: Single-line runs with individual fonts, colours and integer scales on a shared baseline.
End Rem
Type TUISpanLabel Extends TUIDashboardWidget Final
	Private
	Field texts:String[], fonts:TBitmapFont[], colors:UInt[], scales:Int[]
	Field used:Int, totalWidth:Int, baseline:Int, belowBaseline:Int
	Field advances:Int[]

	Public
	Function Create:TUISpanLabel(capacity:Int)
		If capacity < 1 Or capacity > 256 Then Return Null
		Local label:TUISpanLabel = New TUISpanLabel
		label.texts = New String[capacity]
		label.fonts = New TBitmapFont[capacity]
		label.colors = New UInt[capacity]
		label.scales = New Int[capacity]
		label.advances = New Int[capacity]
		Return label
	End Function

	Method SetSpan:Int(index:Int, value:String, font:TBitmapFont, color:UInt, scale:Int = 1)
		If index < 0 Or index >= texts.Length Or Not font Or scale < 1 Or value.Find("~n") >= 0 Or value.Find("~r") >= 0 Then Return False
		totalWidth :- advances[index]
		advances[index] = font.TextWidth(value,scale)
		totalWidth :+ advances[index]
		texts[index] = value
		fonts[index] = font
		colors[index] = color
		scales[index] = scale
		used = Max(used,index+1)
		baseline = 0
		belowBaseline = 0
		For Local i:Int = 0 Until used
			If Not fonts[i] Then Continue
			baseline = Max(baseline,fonts[i].Ascent()*scales[i])
			belowBaseline = Max(belowBaseline,(fonts[i].LineHeight()-fonts[i].Ascent())*scales[i])
		Next
		_Invalidate()
		_RequestLayout()
		Return True
	End Method

	Method PreferredSize(aw:Int, ah:Int, w:Int Var, h:Int Var) Override
		w = totalWidth
		h = baseline+belowBaseline
		If requestedWidth >= 0 Then w = requestedWidth
		If requestedHeight >= 0 Then h = requestedHeight
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local pen:Int
		For Local i:Int = 0 Until used
			If Not fonts[i] Then Continue
			g.SetFont(fonts[i])
			g.SetColorValue(colors[i])
			g.DrawText(texts[i],pen,baseline-fonts[i].Ascent()*scales[i],scales[i])
			pen :+ advances[i]
		Next
		g.EndView()
	End Method
End Type

Rem
bbdoc: Scrolling line chart with a fixed sample ring per series and a shared integer Y axis.
End Rem
Type TUISeriesChart Extends TUIDashboardWidget Final
	Private
	Field capacity:Int, low:Int, high:Int
	Field samples:Int[], counts:Int[], heads:Int[], colors:UInt[]

	Public
	Function Create:TUISeriesChart(seriesCount:Int, sampleCapacity:Int, minimum:Int, maximum:Int)
		If seriesCount < 1 Or sampleCapacity < 2 Or Long(seriesCount)*sampleCapacity > 65536 Or maximum <= minimum Then Return Null
		Local chart:TUISeriesChart = New TUISeriesChart
		chart.capacity = sampleCapacity
		chart.low = minimum
		chart.high = maximum
		chart.samples = New Int[seriesCount*sampleCapacity]
		chart.counts = New Int[seriesCount]
		chart.heads = New Int[seriesCount]
		chart.colors = New UInt[seriesCount]
		For Local i:Int = 0 Until seriesCount
			chart.colors[i] = $ffffff
		Next
		chart.SetSize(128,64)
		Return chart
	End Function

	Method SetSeriesColor(series:Int, color:UInt)
		If series < 0 Or series >= counts.Length Then Return
		colors[series] = color
		_Invalidate()
	End Method

	Method Append:Int(series:Int, value:Int)
		If series < 0 Or series >= counts.Length Then Return False
		samples[series*capacity+heads[series]] = Min(high,Max(low,value))
		heads[series] = (heads[series]+1) Mod capacity
		counts[series] = Min(counts[series]+1,capacity)
		_Invalidate()
		Return True
	End Method

	Private
	' Keep the sample endpoints when clipping. Restarting a diagonal at a tile
	' edge changes its rounding, which can leave a seam through a plot.
	Method Segment(g:TEmbedded2DContext, x0:Int, y0:Int, x1:Int, y1:Int)
		If x0 = x1 Or y0 = y1 Then
			g.FillRect(x0,Min(y0,y1),x1-x0+1,Abs(y1-y0)+1)
			Return
		End If
		Local dx:Int = x1-x0, dy:Int = Abs(y1-y0)
		Local signY:Int = 1
		If y1 < y0 Then signY = -1
		If dx >= dy Then
			Local first:Int = Max(0,g.ViewportX()-x0)
			Local last:Int = Min(dx,g.ViewportX()+g.ViewportWidth()-1-x0)
			For Local stepX:Int = first To last
				g.FillRect(x0+stepX,y0+signY*Int((Long(stepX)*dy+dx/2)/dx),1,1)
			Next
		Else
			Local top:Int = Max(Min(y0,y1),g.ViewportY())
			Local bottom:Int = Min(Max(y0,y1),g.ViewportY()+g.ViewportHeight()-1)
			For Local py:Int = top To bottom
				g.FillRect(x0+Int((Long(Abs(py-y0))*dx+dy/2)/dy),py,1,1)
			Next
		End If
	End Method

	Public
	Method Draw(g:TEmbedded2DContext) Override
		If Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		For Local s:Int = 0 Until counts.Length
			g.SetColorValue(colors[s])
			Local prevX:Int, prevY:Int
			For Local i:Int = 0 Until counts[s]
				Local slot:Int = (heads[s]+capacity-counts[s]+i) Mod capacity
				Local value:Int = samples[s*capacity+slot]
				Local px:Int = Int(Long(capacity-counts[s]+i)*(Width()-1)/(capacity-1))
				Local py:Int = Int((Long(high)-value)*(Height()-1)/(Long(high)-low))
				If i = 0 Then
					g.FillRect(px,py,1,1)
				Else
					Segment(g,prevX,prevY,px,py)
				End If
				prevX = px
				prevY = py
			Next
		Next
		g.EndView()
	End Method
End Type

Rem
bbdoc: Overlay or layout frame with room reserved for an offset shadow and a spaced outline.
about: Add a single automatically sized panel as its child. The outer bounds include
all decoration, so changing, moving and dismissing the frame preserve damage tracking.
End Rem
Type TUIDecoratedFrame Extends TUIContainer Final
	Private
	Field dx:Int, dy:Int, gapSize:Int, thickness:Int
	Field shadow:UInt, outline:UInt

	Public
	Method SetDecoration(offsetX:Int, offsetY:Int, shadowColor:UInt, outlineWidth:Int = 0, outlineGap:Int = 0, outlineColor:UInt = $ffffff)
		dx = Max(-1024,Min(offsetX,1024))
		dy = Max(-1024,Min(offsetY,1024))
		thickness = Max(0,Min(1024,outlineWidth))
		gapSize = Max(0,Min(1024,outlineGap))
		shadow = shadowColor
		outline = outlineColor
		Local margin:Int = thickness+gapSize
		SetPaddingEdges(Max(-dx,margin),Max(-dy,margin),Max(dx,margin),Max(dy,margin))
		_Invalidate()
	End Method

	Method ClipsChildren:Int() Override
		Return True
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local w:Int = Width()-paddingLeft-paddingRight, h:Int = Height()-paddingTop-paddingBottom
		If w > 0 And h > 0 Then
			g.SetColorValue(shadow)
			If dx Or dy Then g.FillRect(paddingLeft+dx,paddingTop+dy,w,h)
			g.SetColorValue(outline)
			For Local edge:Int = 1 To thickness
				Local inset:Int = gapSize+edge
				g.DrawRect(paddingLeft-inset,paddingTop-inset,w+2*inset,h+2*inset)
			Next
		End If
		g.EndView()
	End Method
End Type
?
