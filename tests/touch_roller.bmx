SuperStrict
Framework BRL.StandardIO
Import BRL.System
Import BRL.SystemDefault
Import Embedded.UI.Interactive
Import Embedded.UI.Entry
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
?embedded
Import ESP32.Drivers.Displays.RGB
Import ESP32.Drivers.Touch.GT1151
?

Global ui:TUIContext, touch:TTouchDevice, input:TUITouchInput
Global changes:Int
Global touchSize:Int = 36
Function Changed(source:TUIRoller)
	changes :+ 1
End Function

Function Check(ok:Int, message:String)
	If Not ok Then RuntimeError message
End Function

Function Pointer(id:Int,x:Int,y:Int)
	Local w:Int = ui.Frame().Width()-1, h:Int = ui.Frame().Height()-1
	input.HandleEvent(CreateEvent(id,touch,0,0,(x*10000+w/2)/w,(y*10000+h/2)/h))
	ui.Present()
End Function

Function Numbers:String[](count:Int)
	Local labels:String[] = New String[count]
	For Local i:Int = 0 Until count
		labels[i] = String(i)
		If i < 10 Then labels[i] = "0"+labels[i]
	Next
	Return labels
End Function

?Not embedded
Type TTestTouch Extends TTouchDevice
	Method Width:Int() Override
		Return 240
	End Method
	Method Height:Int() Override
		Return 180
	End Method
	Method PollContacts:Int() Override
		Return 0
	End Method
	Method ContactId:Int(index:Int) Override
		Return 0
	End Method
	Method ContactX:Int(index:Int) Override
		Return 0
	End Method
	Method ContactY:Int(index:Int) Override
		Return 0
	End Method
End Type
?
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
?embedded
Delay(1800)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
Check(panel <> Null,"Korvo panel")
Local cfg:TGT1151Config = ESP32S31Korvo1GT1151Config()
cfg.orientation = panel.Orientation()
touch = TGT1151Touch.Create(cfg,False)
theme.SetFont(Spleen5x8Font(),3)
touchSize = 80
ui = TUIContext.Create(panel,theme)
?Not embedded
touch = New TTestTouch
ui = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(240,180,DisplayPixelFormatRGB565),Null,theme)
?
input = TUITouchInput.Attach(ui,touch)
Check(input <> Null,"Touch binding")
Local screenWidth:Int = ui.Frame().Width(), screenHeight:Int = ui.Frame().Height()
Local labelHeight:Int = theme.label.font.LineHeight()*theme.label.fontScale
Local spacing:Int = touchSize/4
Local panelWidth:Int = touchSize*4+spacing
ui.Root().SetPaddingEdges((screenWidth-panelWidth)/2,(screenHeight-labelHeight-spacing-3*touchSize)/2,0,0)
Local pair:TUIRow = ui.Root().Row()
pair.SetSize(panelWidth,labelHeight+spacing+3*touchSize)
pair.SetGap(spacing)
Local hourColumn:TUIColumn = pair.Column(), minuteColumn:TUIColumn = pair.Column()
For Local col:TUIColumn = EachIn [hourColumn,minuteColumn]
	col.SetWidth(2*touchSize)
	col.SetGap(spacing)
Next
hourColumn.Label("Hours")
minuteColumn.Label("Minutes")
Local hours:TUIRoller = TUIRoller.Create(Numbers(24),touchSize)
Local minutes:TUIRoller = TUIRoller.Create(Numbers(60),touchSize,3,True)
hourColumn.Add(hours)
minuteColumn.Add(minutes)
hours.OnChange(Changed)
minutes.OnChange(Changed)
minutes.SetMomentumEnabled(False)
ui.Present()
Check(hours.Height() = 3*touchSize And minutes.Width() = 2*touchSize,"Touch bounds")
Local x:Int = minutes.X()+minutes.Width()/2, y:Int = minutes.Y()+minutes.Height()/2
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHMOVE,x,y+touchSize*3/4)
Check(minutes.SelectedIndex() = 0 And changes = 0,"Premature drag commit")
Pointer(EVENT_TOUCHUP,x,y+touchSize*3/4)
Check(minutes.SelectedText() = "59" And changes = 1,"Reverse wrap")
Pointer(EVENT_TOUCHDOWN,x,y+touchSize)
Pointer(EVENT_TOUCHUP,x,y+touchSize)
Check(minutes.SelectedIndex() = 0 And changes = 2,"Tap across wrap")
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHMOVE,x,y-touchSize)
Pointer(EVENT_TOUCHUP,minutes.X()-2,y-touchSize)
Check(minutes.SelectedIndex() = 1 And changes = 3,"Outside release lost the preview")
Check(ui.SetFocus(hours) And ui.AdjustFocused(-1) And hours.SelectedIndex() = 0 And changes = 3,"Lower bound")
Check(hours.SetSelectedIndex(22) And ui.AdjustFocused(5) And hours.SelectedIndex() = 23 And changes = 4,"Upper bound")
Check(Not hours.SetSelectedIndex(24) And hours.SelectedIndex() = 23,"Invalid index")
Local hx:Int = hours.X()+hours.Width()/2, hy:Int = hours.Y()+hours.Height()-2
hours.SetSelectedIndex(3)
Pointer(EVENT_TOUCHDOWN,hx,hy)
Pointer(EVENT_TOUCHMOVE,hx,hy-4*touchSize)
Pointer(EVENT_TOUCHUP,hx,hy-4*touchSize)
Check(hours.SelectedIndex() = 7 And changes = 5,"03 to 07 outside the hours box")
minutes.SetMomentumEnabled(True)
minutes.SetSelectedIndex(58)
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHMOVE,x,y-touchSize)
Pointer(EVENT_TOUCHUP,x,y-touchSize)
Check(minutes.SelectedIndex() = 58,"Flick committed before settling")
Delay(420)
ui.Present()
Check(minutes.SelectedIndex() <= 2 And changes = 6,"Flick failed to coast through the wrap")
minutes.SetSelectedIndex(30)
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHMOVE,x,y+touchSize)
Delay(130)
Pointer(EVENT_TOUCHUP,x,y+touchSize)
Check(minutes.SelectedIndex() = 29 And changes = 7,"Paused release coasted")
hours.SetSelectedIndex(1)
minutes.SetSelectedIndex(30)
ui.ClearFocus()
ui.Present()
?Not embedded
' Check that a reverse flick actually draws intermediate motion and that
' catching it by touch prevents a late second selection.
minutes.SetSelectedIndex(30)
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHMOVE,x,y+touchSize)
Pointer(EVENT_TOUCHUP,x,y+touchSize)
Local previous:TDisplayBuffer = TDisplayBuffer.Create(ui.Frame().Width(),ui.Frame().Height(),ui.Frame().Format())
MemCopy(previous.Pixels(),ui.Frame().Pixels(),Size_T(previous.Size()))
Delay(50)
ui.Present()
Local moved:Int
For Local p:Int = 0 Until previous.Size()
	If previous.Pixels()[p] <> ui.Frame().Pixels()[p] Then
		moved = True
		Exit
	End If
Next
Check(moved And minutes.SelectedIndex() = 30,"Missing intermediate glide frame")
Pointer(EVENT_TOUCHDOWN,x,y)
Pointer(EVENT_TOUCHUP,x,y)
Local caught:Int = minutes.SelectedIndex()
Check(caught < 30 And changes = 8,"Catch moving roller")
Delay(420)
ui.Present()
Check(minutes.SelectedIndex() = caught And changes = 8,"Stale glide after interruption")
' A settings page may itself scroll. Gestures beginning on the picker belong
' to it; a drag beginning on the neighbouring row still scrolls the page.
ui.Close()
ui = TUIContext.CreateDisplayOnlyWithBuffer(TDisplayBuffer.Create(240,180,DisplayPixelFormatRGB565),Null,theme)
input = TUITouchInput.Attach(ui,touch)
Local scroll:TUIScrollView = ui.Root().ScrollView()
scroll.SetSize(240,150)
Local nested:TUIRoller = TUIRoller.Create(["One","Two","Three"],30)
nested.SetMomentumEnabled(False)
scroll.Add(nested)
scroll.Label("Other settings").SetHeight(180)
ui.Present()
Local cx:Int = nested.X()+nested.Width()/2, cy:Int = nested.Y()+nested.Height()/2
Pointer(EVENT_TOUCHDOWN,cx,cy)
Pointer(EVENT_TOUCHMOVE,cx,cy-30)
Pointer(EVENT_TOUCHUP,cx,cy-30)
Check(nested.SelectedIndex() = 1 And scroll.ScrollY() = 0,"Roller drag stolen by scroll view")
Pointer(EVENT_TOUCHDOWN,120,140)
Pointer(EVENT_TOUCHMOVE,120,110)
Pointer(EVENT_TOUCHUP,120,110)
Check(scroll.ScrollY() > 0,"Page drag stolen by roller")
?
Print "Touch roller: PASS"
?embedded
If Not touch.StartEvents() Then RuntimeError "Touch polling"
While True
	PollSystem()
	ui.Present()
	Delay(5)
Wend
?
