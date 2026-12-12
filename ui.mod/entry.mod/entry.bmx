' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict
Module Embedded.UI.Entry
?embedded
Import Embedded.UI
Import BRL.KeyCodes

Rem
bbdoc: One focusable control with a copied, fixed key map. OnKey receives a zero-based key index.
End Rem
Type TUIButtonMatrix Extends TUIWidget Final
	Private
	Field keys:String[], columns:Int, rows:Int, current:Int
	Field handler(matrix:TUIButtonMatrix, index:Int)

	Public
	Function Create:TUIButtonMatrix(labels:String[], columnCount:Int)
		Local matrix:TUIButtonMatrix = New TUIButtonMatrix
		If Not matrix.SetKeys(labels,columnCount) Then Return Null
		matrix.clickable = True
		matrix.SetFocusable(True)
		Return matrix
	End Function

	Rem
	bbdoc: Replaces the copied key map and resets the selected key. An invalid map leaves the matrix unchanged.
	End Rem
	Method SetKeys:Int(labels:String[], columnCount:Int)
		If Not labels Or labels.Length < 1 Or labels.Length > 256 Or columnCount < 1 Or columnCount > labels.Length Then Return False
		keys = labels[..]
		columns = columnCount
		rows = (labels.Length+columnCount-1)/columnCount
		current = 0
		SetSize(columnCount*40,rows*32)
		_Invalidate()
		Return True
	End Method

	Method OnKey(callback(matrix:TUIButtonMatrix, index:Int))
		handler = callback
	End Method

	Method KeyLabel:String(index:Int)
		If index >= 0 And index < keys.Length Then Return keys[index]
		Return ""
	End Method

	Method _AdjustFocused:Int(delta:Int) Override
		Local nextIndex:Int = Int(Max(0:Long,Min(Long(keys.Length-1),Long(current)+delta)))
		If nextIndex = current Then Return False
		current = nextIndex
		_Invalidate()
		Return True
	End Method

	Private
	Method KeyAt:Int(px:Int, py:Int)
		If Not Contains(px,py) Then Return -1
		' Match floor-divided drawing boundaries even for uneven dimensions.
		Local col:Int = Int((Long(px-X()+1)*columns-1)/Width())
		Local row:Int = Int((Long(py-Y()+1)*rows-1)/Height())
		Local index:Int = row*columns+col
		If index >= keys.Length Then Return -1
		Return index
	End Method

	Public
	Method _BeginPointer:Int(px:Int, py:Int) Override
		Return _TrackPointer(px,py)
	End Method

	Method _TrackPointer:Int(px:Int, py:Int) Override
		Local index:Int = KeyAt(px,py)
		_SetPressed(index >= 0)
		If index >= 0 And index <> current Then
			current = index
			_Invalidate()
		End If
		Return True
	End Method

	Method _ActivatePointer:Int(px:Int, py:Int) Override
		Local index:Int = KeyAt(px,py)
		If index < 0 Then Return False
		current = index
		Return _ActivateFocused()
	End Method

	Method _ActivateFocused:Int() Override
		If Not Enabled() Or Not keys.Length Then Return False
		If handler Then handler(Self,current)
		Return True
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not Context() Or Not keys.Length Or Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local theme:TUITheme = Context().Theme()
		For Local i:Int = 0 Until keys.Length
			Local col:Int = i Mod columns, row:Int = i/columns
			Local left:Int = Int(Long(col)*Width()/columns), top:Int = Int(Long(row)*Height()/rows)
			Local w:Int = Int(Long(col+1)*Width()/columns)-left
			Local h:Int = Int(Long(row+1)*Height()/rows)-top
			If Not g.BeginView(left,top,w,h) Then Continue
			Local style:TUIStyle = theme.button
			If Not Enabled() Then
				style = theme.buttonDisabled
			ElseIf current = i And Pressed() Then
				style = theme.buttonPressed
			End If
			If uiStyle Then style = uiStyle
			If style.backgroundVisible Then style.FillBackground(g,0,0,w,h,style.cornerRadius)
			g.SetColorValue(style.border)
			g.DrawRoundRect(0,0,w,h,style.cornerRadius)
			If i = current And Focused() Then
				g.SetColorValue(theme.focusColor)
				g.DrawRect(1,1,w-2,h-2)
			End If
			If style.font Then
				g.SetFont(style.font)
				g.SetColorValue(style.foreground)
				g.DrawText(keys[i],(w-style.font.TextWidth(keys[i],style.fontScale))/2,(h-style.font.LineHeight()*style.fontScale)/2,style.fontScale)
			End If
			g.EndView()
		Next
		g.EndView()
	End Method
End Type

Private
Function _UIEntrySingleLine:Int(s:String)
	Local i:Int
	While i < s.Length
		Local c:Int = s[i]
		If c < 32 Or (c >= 127 And c <= 159) Or c = $2028 Or c = $2029 Then Return False
		If c >= $d800 And c <= $dfff Then
			If c > $dbff Or i+1 >= s.Length Then Return False
			i :+ 1
			If s[i] < $dc00 Or s[i] > $dfff Then Return False
		End If
		i :+ 1
	Wend
	Return True
End Function
Public

Rem
bbdoc: Capacity-limited, single-line editor. Capacity counts UTF-16 code units.
about: BeginEdit snapshots the accepted text. Insert, MoveCursor, Backspace and
DeleteForward are shared by physical-key and on-screen input. Accept keeps edits
and Cancel restores the snapshot. Painting uses strings retained between edits.
End Rem
Type TUITextField Extends TUIWidget Final
	Private
	Field value:String, snapshot:String, prefix:String
	Field limit:Int, caret:Int, editing:Int
	Field finished(field:TUITextField, accepted:Int)

	Public
	Function Create:TUITextField(capacity:Int, initial:String = "")
		If capacity < 1 Or capacity > 65535 Or initial.Length > capacity Or Not _UIEntrySingleLine(initial) Then Return Null
		Local field:TUITextField = New TUITextField
		field.limit = capacity
		field.value = initial
		field.caret = initial.Length
		field.prefix = initial
		field.clickable = True
		field.SetFocusable(True)
		field.SetSize(160,32)
		Return field
	End Function

	Private
	Method Changed()
		prefix = value[..caret]
		_Invalidate()
	End Method

	Public
	Method Text:String()
		Return value
	End Method

	Method OnFinish(callback(field:TUITextField, accepted:Int))
		finished = callback
	End Method

	Method BeginEdit()
		If editing Or Not Enabled() Then Return
		snapshot = value
		editing = True
		_Invalidate()
	End Method

	Method _ActivateFocused:Int() Override
		BeginEdit()
		Return editing
	End Method

	Method _ActivatePointer:Int(px:Int, py:Int) Override
		Return _ActivateFocused()
	End Method

	Method Insert:Int(s:String)
		If Not editing Or Not Enabled() Or Not s.Length Or s.Length > limit-value.Length Or Not _UIEntrySingleLine(s) Then Return False
		value = prefix+s+value[caret..]
		caret :+ s.Length
		Changed()
		Return True
	End Method

	Private
	Method Previous:Int()
		If caret <= 0 Then Return 0
		If value[caret-1] >= $dc00 And value[caret-1] <= $dfff Then Return caret-2
		Return caret-1
	End Method

	Method Following:Int()
		If caret >= value.Length Then Return caret
		If value[caret] >= $d800 And value[caret] <= $dbff Then Return caret+2
		Return caret+1
	End Method

	Public
	Method MoveCursor(direction:Int)
		If Not editing Or Not Enabled() Or Not direction Then Return
		If direction < 0 Then caret = Previous() Else caret = Following()
		Changed()
	End Method

	Method Backspace:Int()
		If Not editing Or Not Enabled() Or caret = 0 Then Return False
		Local start:Int = Previous()
		value = value[..start]+value[caret..]
		caret = start
		Changed()
		Return True
	End Method

	Method DeleteForward:Int()
		If Not editing Or Not Enabled() Or caret = value.Length Then Return False
		value = prefix+value[Following()..]
		Changed()
		Return True
	End Method

	Method Accept()
		If Not editing Then Return
		editing = False
		snapshot = ""
		_Invalidate()
		If finished Then finished(Self,True)
	End Method

	Method Cancel()
		If Not editing Then Return
		value = snapshot
		caret = value.Length
		editing = False
		snapshot = ""
		Changed()
		If finished Then finished(Self,False)
	End Method

	Method HandleKeyEvent:Int(event:TEvent)
		If Not editing Or Not Enabled() Or Not event Then Return False
		If event.id = EVENT_KEYCHAR Then
			Local c:Int = event.data
			If c < 0 Or c > $10ffff Then Return False
			If c <= $ffff Then Return Insert(Chr(c))
			c :- $10000
			Return Insert(Chr($d800+(c Shr 10))+Chr($dc00+(c & 1023)))
		End If
		If event.id <> EVENT_KEYDOWN And event.id <> EVENT_KEYREPEAT Then Return False
		Select event.data
			Case KEY_LEFT
				MoveCursor(-1)
			Case KEY_RIGHT
				MoveCursor(1)
			Case KEY_BACKSPACE
				Return Backspace()
			Case KEY_DELETE
				Return DeleteForward()
			Case KEY_ENTER
				Accept()
			Case KEY_ESCAPE
				Cancel()
			Default
				Return False
		End Select
		Return True
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not Context() Or Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local style:TUIStyle = Context().Theme().control
		If Not Enabled() Then style = Context().Theme().controlDisabled
		If uiStyle Then style = uiStyle
		If style.backgroundVisible Then style.FillBackground(g,0,0,Width(),Height(),style.cornerRadius)
		g.SetColorValue(style.border)
		g.DrawRoundRect(0,0,Width(),Height(),style.cornerRadius)
		Local w:Int = Width()-4
		If style.font And g.BeginView(2,1,w,Height()-2) Then
			Local h:Int = style.font.LineHeight()*style.fontScale
			Local y:Int = (Height()-2-h)/2
			Local cursorX:Int = style.font.TextWidth(prefix,style.fontScale)
			Local scroll:Int
			If editing Then scroll = Max(0,cursorX-w+1)
			g.SetFont(style.font)
			g.SetColorValue(style.foreground)
			g.DrawText(value,-scroll,y,style.fontScale)
			If editing Then g.FillRect(cursorX-scroll,y,1,h)
			g.EndView()
		End If
		g.EndView()
	End Method
End Type

Rem
bbdoc: Reusable popup for exact integer and fixed-point stepper entry.
about: Attach the same instance to steppers in a screen with SetEditor(). Draft
changes stay local until OK. Back, Cancel and tapping outside discard the draft.
End Rem
Type TUINumericKeypad Extends TUIStepperEditor Final
	Private
	Field pad:TUIButtonMatrix
	Field readout:TUILabel, hint:TUILabel
	Field draft:String
	Field keyTarget:Int
	Field signedReplacement:Int
	Field replaceFirst:Int, places:Int, keyMode:Int = -1

	Public
	Function Create:TUINumericKeypad()
		Return New TUINumericKeypad
	End Function

	Method New()
		layoutDirection = 2
		SetPadding(4)
		SetBackgroundVisible(True)
		readout = Label("")
		hint = Label("")
		pad = TUIButtonMatrix.Create(["0"],1)
		pad.OnKey(_UINumberKey)
		Add(pad)
	End Method

	Method DefaultStyle:TUIStyle() Override
		If Context() Then Return Context().Theme().card
		Return Super.DefaultStyle()
	End Method

	Rem
	bbdoc: Requests a minimum width and height in display pixels for each numeric key.
	about: Choose this from the physical panel density. Smaller screens constrain the popup to fit.
	Zero uses the font-based default. The setting takes effect when the keypad opens.
	End Rem
	Method SetKeyTargetSize(pixels:Int)
		keyTarget = Max(0,Min(65535,pixels))
	End Method

	Method Open:Int(source:TUIStepper) Override
		If Not source Or Not source.Enabled() Then Return False
		Local ui:TUIContext = source.Context()
		If Not ui Or ui.ActiveOverlay() Then Return False
		If Context() And Context().ActiveOverlay() = Self Then Return False
		If Not ui.SetFocus(source) Then Return False
		places = source.DecimalPlaces()
		Local mode:Int = (places > 0) + 2*(source.Minimum() < 0)
		If keyMode <> mode Then
			Local keys:String[] = ["7","8","9","Del","4","5","6","Clear","1","2","3","OK","0"]
			If places Then keys :+ ["."]
			If source.Minimum() < 0 Then keys :+ ["+/-"]
			keys :+ ["Cancel"]
			pad.SetKeys(keys,4)
			keyMode = mode
		End If
		draft = source.ValueText()
		replaceFirst = True
		signedReplacement = False
		readout.SetText(draft,False)
		hint.SetText("Enter value",False)
		Local style:TUIStyle = ui.Theme().label
		Local line:Int = 20
		If style.font Then line = style.font.LineHeight()*style.fontScale + style.paddingTop + style.paddingBottom + 2
		Local sw:Int = ui.Graphics().ScreenWidth(), sh:Int = ui.Graphics().ScreenHeight()
		Local w:Int = Min(sw,Max(200,line*10)), h:Int = Min(sh,Max(176,line*7+8))
		If keyTarget > 0 Then
			Local keyWidth:Int = keyTarget
			Local buttonStyle:TUIStyle = ui.Theme().button
			If buttonStyle.font Then
				keyWidth = Max(keyWidth,buttonStyle.font.TextWidth("Cancel",buttonStyle.fontScale)+buttonStyle.paddingLeft+buttonStyle.paddingRight)
			End If
			w = Min(sw,Max(w,4*keyWidth+paddingLeft+paddingRight))
			h = Min(sh,Max(h,4*keyTarget+2*line+paddingTop+paddingBottom+2*gap))
		End If
		Local header:Int = Min(line,Max(1,(h-8)/6))
		readout.SetHeight(header)
		hint.SetHeight(header)
		pad.SetSize(UILayoutFill,UILayoutFill)
		Return ui.ShowOverlay(Self,(sw-w)/2,(sh-h)/2,w,h)
	End Method

	Private
	Method Parse:Int(value:Int Var)
		Local i:Int, digits:Int, fractional:Int, point:Int
		Local magnitude:Long
		Local negative:Int = draft.StartsWith("-")
		If negative Then i = 1
		While i < draft.Length
			Local c:Int = draft[i]
			If c = 46 Then
				If point Or Not places Then Return False
				point = True
			Else
				If c < 48 Or c > 57 Then Return False
				digits :+ 1
				magnitude = magnitude*10+c-48
				If magnitude > 2147483648:Long Then Return False
				If point Then fractional :+ 1
			End If
			i :+ 1
		Wend
		If Not digits Or fractional > places Then Return False
		While fractional < places
			magnitude :* 10
			If magnitude > 2147483648:Long Then Return False
			fractional :+ 1
		Wend
		If negative Then magnitude = -magnitude
		If magnitude > 2147483647:Long Then Return False
		value = Int(magnitude)
		Return True
	End Method

	Public
	Method _Key(key:String)
		Local ui:TUIContext = Context()
		If Not ui Or ui.ActiveOverlay() <> Self Then Return
		Local source:TUIStepper = TUIStepper(ui.overlayPreviousFocus)
		If Not source Or source.Context() <> ui Then
			ui.DismissOverlay()
			Return
		End If
		Select key
			Case "Cancel"
				ui.DismissOverlay()
				Return
			Case "OK"
				Local value:Int
				If Not Parse(value) Or source.DecimalPlaces() <> places Or value < source.Minimum() Or value > source.Maximum() Then
					hint.SetText("Invalid value",False)
					Return
				End If
				ui.DismissOverlay()
				If source.Focused() Then source._SetUserValue(value)
				Return
			Case "Clear"
				draft = ""
			Case "Del"
				If draft.Length Then draft = draft[..draft.Length-1]
			Case "+/-"
				If source.Minimum() >= 0 Then Return
				If draft.StartsWith("-") Then draft = draft[1..] Else draft = "-"+draft
				If replaceFirst Then
					signedReplacement = draft.StartsWith("-")
					readout.SetText(draft,False)
					Return
				End If
			Default
				If replaceFirst Then
					If signedReplacement Then draft = "-" Else draft = ""
				End If
				If key = "." Then
					If Not places Or draft.Find(".") >= 0 Then Return
				Else
					If key.Length <> 1 Or key[0] < 48 Or key[0] > 57 Then Return
					Local dot:Int = draft.Find(".")
					If dot >= 0 And draft.Length-dot-1 >= places Then Return
				End If
				If draft.Length >= 12 Then Return
				draft :+ key
		End Select
		replaceFirst = False
		readout.SetText(draft,False)
		hint.SetText("",False)
	End Method
End Type

Rem
bbdoc: Vertical option picker with a fixed centre band. Drag and release to snap, or tap a visible row.
End Rem
Type TUIRoller Extends TUIWidget Final
	Private
	Field items:String[], visibleRows:Int, wrapping:Int
	Field selected:Int, preview:Int, offset:Int
	Field startY:Int, tracking:Int, dragged:Int
	Field dragOrigin:Int, dragOffset:Int, sampleY:Int, sampleTime:UInt, velocity:Int
	Field momentum:Int = True
	Field glideTime:UInt, glideDuration:Int, glideOrigin:Int, glideFrom:Int, glideTo:Int
	Field changed(roller:TUIRoller)

	Public
	Rem
	bbdoc: Copies a nonempty list of options. Supply an odd visible row count and a desired touch height in pixels.
	End Rem
	Function Create:TUIRoller(options:String[], rowHeight:Int = 48, rows:Int = 3, wrap:Int = False)
		If Not options Or options.Length = 0 Or rowHeight < 1 Or rows < 1 Or rows > 31 Or (rows Mod 2) = 0 Then Return Null
		If Long(rowHeight)*Max(rows,2) > 65535 Then Return Null
		Local roller:TUIRoller = New TUIRoller
		roller.items = options[..]
		roller.visibleRows = rows
		roller.wrapping = wrap
		roller.SetSize(2*rowHeight,rows*rowHeight)
		roller.SetFocusable(True)
		roller.clickable = True
		Return roller
	End Function

	Method SelectedIndex:Int()
		Return selected
	End Method

	Method SelectedText:String()
		Return items[selected]
	End Method

	Rem
	bbdoc: Selects a valid index silently. An invalid index leaves the selection unchanged.
	End Rem
	Method SetSelectedIndex:Int(index:Int)
		If index < 0 Or index >= items.Length Then Return False
		glideDuration = 0
		tracking = False
		dragged = False
		selected = index
		preview = selected
		offset = 0
		_Invalidate()
		Return True
	End Method

	Method OnChange(callback(roller:TUIRoller))
		changed = callback
	End Method

	Rem
	bbdoc: Enables a short decelerating glide after a flick. Disabling it settles an active glide on the displayed row.
	End Rem
	Method SetMomentumEnabled(enabled:Int)
		momentum = enabled <> 0
		If Not momentum And glideDuration Then Settle()
	End Method

	Private
	Method Settle()
		glideDuration = 0
		offset = 0
		_Invalidate()
		SelectValue(preview)
	End Method

	Method IndexAt:Int(position:Long)
		If wrapping Then
			Local index:Int = Int(position Mod items.Length)
			If index < 0 Then index :+ items.Length
			Return index
		End If
		Return Int(Max(0:Long,Min(Long(items.Length-1),position)))
	End Method

	Method SelectValue(index:Int)
		If index = selected Then Return
		SetSelectedIndex(index)
		If changed Then changed(Self)
		EmitEvent(CreateEvent(EVENT_UISELECTIONCHANGED,Self,index))
	End Method

	Method RowPixels:Int()
		Return Max(1,Height()/visibleRows)
	End Method

	Public
	Method _OwnsVerticalDrag:Int() Override
		Return True
	End Method

	Method _BeginPointer:Int(x:Int,y:Int) Override
		startY = y
		If Not glideDuration Then
			preview = selected
			offset = 0
		End If
		glideDuration = 0
		dragOrigin = preview
		dragOffset = offset
		sampleY = y
		sampleTime = UInt(MilliSecs())
		velocity = 0
		tracking = True
		dragged = False
		Return True
	End Method

	Method _TrackPointer:Int(x:Int,y:Int) Override
		If Not tracking Then Return False
		Local size:Int = RowPixels()
		Local distance:Long = Long(startY)-y
		If Not dragged And Abs(distance) < Min(6,Max(1,size/4)) Then Return True
		dragged = True
		Local now:UInt = UInt(MilliSecs())
		Local elapsed:UInt = now-sampleTime
		If y <> sampleY Then
			Local speed:Long = (Long(sampleY)-y)*1000/Max(12:Long,Long(elapsed))
			Local limit:Int = 16*size
			Local latest:Int = Int(Max(-Long(limit),Min(Long(limit),speed)))
			If elapsed > 120 Or (velocity > 0) <> (latest > 0) Or Not velocity Then
				velocity = latest
			Else
				velocity = (velocity+2*latest)/3
			End If
			sampleY = y
			sampleTime = now
		ElseIf elapsed >= 100 Then
			velocity = 0
		End If
		Position(dragOrigin,distance-dragOffset)
		Return True
	End Method

	Private
	Method Position(origin:Int,distance:Long)
		Local size:Int = RowPixels()
		If Not wrapping Or items.Length = 1 Then
			distance = Max(-Long(origin)*size,Min(Long(items.Length-1-origin)*size,distance))
		End If
		Local steps:Long = (Abs(distance)+size/2)/size
		If distance < 0 Then steps = -steps
		Local index:Int = IndexAt(origin+steps)
		Local shift:Int = Int(steps*size-distance)
		If preview <> index Or offset <> shift Then
			preview = index
			offset = shift
			_Invalidate()
		End If
	End Method

	Method ReleaseDrag()
		Local size:Int = RowPixels()
		If Not momentum Or Abs(velocity) < 3*size Or items.Length = 1 Then
			Settle()
			Return
		End If
		' Project a short distance, round the destination to a row and ease
		' to it from the current sub-row position using elapsed wall time.
		glideOrigin = preview
		glideFrom = -offset
		Local projected:Int = glideFrom + velocity*160/1000
		Local rows:Int = (Abs(projected)+size/2)/size
		If projected < 0 Then rows = -rows
		If Not wrapping Then rows = IndexAt(Long(preview)+rows)-preview
		glideTo = rows*size
		If glideTo = glideFrom Or ((glideTo > glideFrom) <> (velocity > 0)) Then
			Settle()
			Return
		End If
		glideDuration = Min(400,Max(100,Int(2000:Long*Abs(glideTo-glideFrom)/Abs(velocity))))
		glideTime = UInt(MilliSecs())
	End Method

	Public
	Method _HasCapturedDrag:Int() Override
		Return tracking And dragged
	End Method

	Method _UpdateMomentum(now:UInt) Override
		If Not glideDuration Then Return
		Local elapsed:UInt = now-glideTime
		If elapsed >= UInt(glideDuration) Then
			Position(glideOrigin,glideTo)
			Settle()
		Else
			Local left:Long = glideDuration-Int(elapsed)
			Position(glideOrigin,glideTo+Long(glideFrom-glideTo)*left*left/(Long(glideDuration)*glideDuration))
		End If
	End Method

	Method _EndPointer() Override
		tracking = False
		If dragged Then _Invalidate()
	End Method

	Method _ActivatePointer:Int(x:Int,y:Int) Override
		If Not Enabled() Or (Not dragged And Not Contains(x,y)) Then Return False
		If dragged Then
			If Contains(x,y) Then ReleaseDrag() Else Settle()
		Else
			Local size:Int = RowPixels()
			Local top:Int = Y()+(Height()-size)/2
			Local row:Int = (y-top)/size
			If y < top And (y-top) Mod size <> 0 Then row :- 1
			SelectValue(IndexAt(Long(dragOrigin)+row))
		End If
		dragged = False
		Return True
	End Method

	Method _AdjustFocused:Int(delta:Int) Override
		If Not Enabled() Then Return False
		SelectValue(IndexAt(Long(selected)+delta))
		Return True
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not Context() Or Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local theme:TUITheme = Context().Theme()
		Local base:TUIStyle = theme.control, band:TUIStyle = theme.controlActive
		If uiStyle Then base = uiStyle
		If Not Enabled() Then
			base = theme.controlDisabled
			band = base
		End If
		Local size:Int = RowPixels(), top:Int = (Height()-size)/2
		If base.backgroundVisible Then base.FillBackground(g,0,0,Width(),Height(),base.cornerRadius)
		If band.backgroundVisible Then band.FillBackground(g,0,top,Width(),size)
		g.SetColorValue(band.border)
		g.FillRect(0,top,Width(),1)
		g.FillRect(0,top+size-1,Width(),1)
		Local centre:Int = selected, shift:Int
		If tracking Or glideDuration Then
			centre = preview
			shift = offset
		End If
		Local radius:Int = visibleRows/2+1
		For Local row:Int = -radius To radius
			Local position:Long = Long(centre)+row
			If (Not wrapping Or items.Length = 1) And (position < 0 Or position >= items.Length) Then Continue
			Local y:Int = top+row*size+shift
			If y >= g.ViewportY()+g.ViewportHeight() Or y+size <= g.ViewportY() Then Continue
			Local style:TUIStyle = base
			If row = 0 Then style = band
			If Not style.font Then Continue
			Local label:String = items[IndexAt(position)]
			g.SetColorValue(style.foreground)
			g.SetFont(style.font)
			g.DrawText(label,(Width()-style.font.TextWidth(label,style.fontScale))/2,y+(size-style.font.LineHeight()*style.fontScale)/2,style.fontScale)
		Next
		g.EndView()
	End Method
End Type

Rem
bbdoc: Fixed-point numeric control with a selectable digit and decrement/increment buttons.
about: Values and range limits are integers in the smallest displayed unit. Digit
zero is the rightmost digit. Selecting a digit changes the adjustment size.
End Rem
Type TUISpinBox Extends TUIRangeWidget Final
	Private
	Field places:Int, digits:Int = 1, selected:Int, targetSize:Int = 48
	Field glyphs:String[] = ["0","1","2","3","4","5","6","7","8","9"]
	Field changed(box:TUISpinBox)

	Public
	Function Create:TUISpinBox(minimum:Int, maximum:Int, initial:Int, decimalPlaces:Int = 0, targetPixels:Int = 48)
		If maximum < minimum Or decimalPlaces < 0 Or decimalPlaces > 9 Or targetPixels < 1 Or targetPixels > 65535 Then Return Null
		Local box:TUISpinBox = New TUISpinBox
		box.places = decimalPlaces
		box.targetSize = targetPixels
		box.SetRange(minimum,maximum)
		box.SetValue(initial)
		box.SetFocusable(True)
		box.clickable = True
		Return box
	End Function

	Method SetRange(minimum:Int, maximum:Int) Override
		Super.SetRange(minimum,maximum)
		Local magnitude:Long = Max(Abs(Long(minimumValue)),Abs(Long(maximumValue)))
		Local count:Int = 1
		While magnitude >= 10
			count :+ 1
			magnitude :/ 10
		Wend
		count = Max(count,places+1)
		If count <> digits Then
			digits = count
			selected = Min(selected,digits-1)
			_RequestLayout()
			_Invalidate()
		End If
	End Method

	Method PreferredSize(aw:Int, ah:Int, w:Int Var, h:Int Var) Override
		w = targetSize*(digits+2)
		h = targetSize
		If requestedWidth >= 0 Then w = requestedWidth
		If requestedHeight >= 0 Then h = requestedHeight
	End Method

	Method OnChange(callback(box:TUISpinBox))
		changed = callback
	End Method

	Method SelectedDigit:Int()
		Return selected
	End Method

	Method SetSelectedDigit:Int(digit:Int)
		If digit < 0 Or digit >= digits Then Return False
		If digit <> selected Then
			DamageDigit(selected)
			selected = digit
			DamageDigit(selected)
		End If
		Return True
	End Method

	Private
	Method Edge:Int(cell:Int)
		Return Int(Long(Width())*cell/(digits+2))
	End Method

	Method DamageDigit(digit:Int)
		Local cell:Int = digits-digit
		_InvalidateArea(X()+Edge(cell),Y(),X()+Edge(cell+1),Y()+Height())
	End Method

	Public
	Method _InvalidateValue(previous:Int) Override
		_InvalidateArea(X()+Edge(1),Y(),X()+Edge(digits+1),Y()+Height())
	End Method

	Method _AdjustFocused:Int(delta:Int) Override
		If Not Enabled() Then Return False
		Local stepSize:Long = 1
		For Local i:Int = 0 Until selected
			stepSize :* 10
		Next
		Local nextValue:Int = Int(Max(Long(minimumValue),Min(Long(maximumValue),currentValue+Long(delta)*stepSize)))
		If nextValue <> currentValue Then
			SetValue(nextValue)
			If changed Then changed(Self)
			EmitEvent(CreateEvent(EVENT_UIVALUECHANGED,Self,nextValue))
		End If
		Return True
	End Method

	Method _ActivateFocused:Int() Override
		If Not Enabled() Then Return False
		Return SetSelectedDigit((selected+1) Mod digits)
	End Method

	Method _ActivatePointer:Int(px:Int,py:Int) Override
		If Not Enabled() Or Not Contains(px,py) Then Return False
		Local cell:Int = Int((Long(px-X()+1)*(digits+2)-1)/Width())
		If cell = 0 Then Return _AdjustFocused(-1)
		If cell = digits+1 Then Return _AdjustFocused(1)
		Return SetSelectedDigit(digits-cell)
	End Method

	Method Draw(g:TEmbedded2DContext) Override
		If Not Context() Or Not g.BeginView(X(),Y(),Width(),Height()) Then Return
		Local theme:TUITheme = Context().Theme()
		Local base:TUIStyle = theme.control, active:TUIStyle = theme.controlActive
		If uiStyle Then base = uiStyle
		If Not Enabled() Then
			base = theme.controlDisabled
			active = base
		End If
		If base.backgroundVisible Then base.FillBackground(g,0,0,Width(),Height(),base.cornerRadius)
		Local magnitude:Long = Abs(Long(currentValue))
		For Local cell:Int = digits+1 To 0 Step -1
			Local digit:Int = digits-cell
			Local label:String
			If cell = digits+1 Then
				label = "+"
			ElseIf cell = 0 Then
				label = "-"
			Else
				label = glyphs[Int(magnitude Mod 10)]
				magnitude :/ 10
			End If
			Local left:Int = Edge(cell), w:Int = Edge(cell+1)-left
			If left >= g.ViewportX()+g.ViewportWidth() Or left+w <= g.ViewportX() Then Continue
			If Not g.BeginView(left,0,w,Height()) Then Continue
			Local style:TUIStyle = base
			If digit = selected Then
				style = active
				If style.backgroundVisible Then style.FillBackground(g,0,0,w,Height())
				g.SetColorValue(style.foreground)
				g.FillRect(0,Height()-2,w,2)
			End If
			If cell = 1 Or cell = digits+1 Then
				g.SetColorValue(base.border)
				g.FillRect(0,0,1,Height())
			End If
			If style.font Then
				g.SetFont(style.font)
				g.SetColorValue(style.foreground)
				Local y:Int = (Height()-style.font.LineHeight()*style.fontScale)/2
				Local x:Int = (w-style.font.TextWidth(label,style.fontScale))/2
				g.DrawText(label,x,y,style.fontScale)
				Local prefix:String
				If cell = 1 And currentValue < 0 Then prefix = "-"
				If places > 0 And digit = places-1 Then prefix = "."
				If prefix Then g.DrawText(prefix,Max(0,x-style.font.TextWidth(prefix,style.fontScale)),y,style.fontScale)
			End If
			g.EndView()
		Next
		g.EndView()
	End Method
End Type

Private
Function _UINumberKey(matrix:TUIButtonMatrix,index:Int)
	Local owner:TUINumericKeypad = TUINumericKeypad(matrix.Parent())
	If owner Then owner._Key(matrix.KeyLabel(index))
End Function
Public
?
