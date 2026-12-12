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
Global touchSize:Int = 28
Function Changed(source:TUISpinBox)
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

Function TapCell(box:TUISpinBox, cell:Int, count:Int)
	Local x:Int = box.X()+(2*cell+1)*box.Width()/(2*count)
	Local y:Int = box.Y()+box.Height()/2
	Pointer(EVENT_TOUCHDOWN,x,y)
	Pointer(EVENT_TOUCHUP,x,y)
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
Local width:Int = 8*touchSize
Local form:TUIColumn = ui.Root()
Local line:Int = theme.label.font.LineHeight()*theme.label.fontScale
form.SetPaddingEdges((ui.Frame().Width()-width)/2,(ui.Frame().Height()-touchSize-line-12)/2,(ui.Frame().Width()-width)/2,0)
form.SetGap(12)
form.Label("Frequency (MHz)")
Local box:TUISpinBox = TUISpinBox.Create(0,999999,145500,3,touchSize)
form.Add(box)
box.OnChange(Changed)
ui.Present()
Check(box.Width() = width And box.Height() = touchSize,"Finger target size")
TapCell(box,4,8)
Check(box.SelectedDigit() = 2 And changes = 0,"Select tenths")
TapCell(box,7,8)
Check(box.Value() = 145600 And changes = 1,"Tenths increment")
TapCell(box,6,8)
TapCell(box,0,8)
Check(box.Value() = 145599 And changes = 2,"Borrow across digits")
Check(ui.ActivateFocused() And box.SelectedDigit() = 1,"Focus digit navigation")
Check(ui.AdjustFocused(-1) And box.Value() = 145589 And changes = 3,"Focus adjustment")
box.SetValue(999999)
TapCell(box,7,8)
Check(box.Value() = 999999 And changes = 3,"Maximum boundary")
box.SetRange(-2147483647-1,2147483647)
Check(box.SetSelectedDigit(9) And ui.AdjustFocused(-2147483647),"Large signed step")
Check(box.Value() = -2147483647-1 And changes = 4,"Minimum boundary")
ui.Present()
box.SetRange(0,999999)
Check(box.SelectedDigit() = 5 And Not box.SetSelectedDigit(6),"Range resize")
box.SetValue(145500)
box.SetSelectedDigit(2)
ui.ClearFocus()
ui.Present()
Print "Touch spinbox: PASS"
?embedded
If Not touch.StartEvents() Then RuntimeError "Touch polling"
While True
	PollSystem()
	ui.Present()
	Delay(5)
Wend
?
