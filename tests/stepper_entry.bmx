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
Function Changed(source:TUIStepper)
	changes :+ 1
End Function

Function Check(ok:Int, message:String)
	If Not ok Then RuntimeError message
End Function

Function Tap(x:Int,y:Int)
	Local w:Int = ui.Frame().Width()-1, h:Int = ui.Frame().Height()-1
	Local nx:Int = (x*10000+w/2)/w, ny:Int = (y*10000+h/2)/h
	input.HandleEvent(CreateEvent(EVENT_TOUCHDOWN,touch,0,0,nx,ny))
	input.HandleEvent(CreateEvent(EVENT_TOUCHUP,touch,0,0,nx,ny))
	ui.Present()
End Function

Function PressKey(key:String)
	Local overlay:TUIContainer = ui.ActiveOverlay()
	Check(overlay <> Null,"Keypad missing")
	Local matrix:TUIButtonMatrix = TUIButtonMatrix(overlay.Child(2))
	For Local i:Int = 0 Until 16
		If matrix.KeyLabel(i) <> key Then Continue
		Tap(matrix.X()+((i Mod 4)*2+1)*matrix.Width()/8,matrix.Y()+((i/4)*2+1)*matrix.Height()/8)
		Return
	Next
	RuntimeError "Missing key "+key
End Function

Function OpenPad(control:TUIStepper)
	Tap(control.X()+control.Width()/2,control.Y()+control.Height()/2)
	Check(ui.ActiveOverlay() <> Null,"Centre tap did not open keypad")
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
Local labelHeight:Int = theme.label.font.LineHeight()*theme.label.fontScale
Local spacing:Int = touchSize/8
Local formWidth:Int = Min(ui.Frame().Width()-2*spacing,5*touchSize)
Local insetX:Int = (ui.Frame().Width()-formWidth)/2
Local insetY:Int = Max(0,(ui.Frame().Height()-2*(labelHeight+touchSize)-5*spacing)/2)
Local form:TUIColumn = ui.Root()
form.SetPaddingEdges(insetX,insetY,insetX,0)
form.SetGap(spacing)
form.Label("Temperature")
Local thermostat:TUIStepper = form.DecimalStepper(-20,40,21.5,0.5,1)
thermostat.SetHeight(touchSize)
Local counterLabel:TUILabel = form.Label("Count")
counterLabel.SetMarginEdges(0,2*spacing,0,0)
Local count:TUIStepper = form.Stepper(0,2000,250,1)
count.SetHeight(touchSize)
thermostat.OnChange(Changed)
count.OnChange(Changed)
ui.Present()
Check(count.Height() >= touchSize And count.Width()/3 >= touchSize And count.Width() = formWidth,"Stepper touch bounds")
Tap(count.X()+count.Width()/2,count.Y()+count.Height()/2)
Check(Not ui.ActiveOverlay() And changes = 0,"Default centre behaviour")
Local editor:TUINumericKeypad = TUINumericKeypad.Create()
editor.SetKeyTargetSize(touchSize)
count.SetEditor(editor)
thermostat.SetEditor(editor)
OpenPad(count)
Local matrix:TUIButtonMatrix = TUIButtonMatrix(editor.Child(2))
Check(matrix.Width()/4 >= touchSize And matrix.Height()/4 >= touchSize,"Keypad touch bounds")
Print "TOUCH,stepper="+count.Width()+"x"+count.Height()+",key="+(matrix.Width()/4)+"x"+(matrix.Height()/4)
PressKey("1")
PressKey("8")
PressKey("0")
PressKey("0")
Check(count.Value() = 250 And changes = 0,"Draft leaked")
PressKey("OK")
Check(count.Value() = 1800 And changes = 1 And count.Focused(),"Commit or focus restoration")
OpenPad(count)
PressKey("9")
PressKey("9")
PressKey("9")
PressKey("9")
PressKey("OK")
Check(ui.ActiveOverlay() = editor And count.Value() = 1800,"Range rejection")
PressKey("Cancel")
Check(Not ui.ActiveOverlay() And changes = 1,"Cancel notification")
OpenPad(thermostat)
PressKey("5")
PressKey(".")
PressKey("2")
PressKey("+/-")
PressKey("OK")
Check(thermostat.Value() = -52 And changes = 2,"Fixed point commit")
OpenPad(thermostat)
PressKey("Clear")
PressKey("OK")
Check(ui.ActiveOverlay() = editor,"Empty draft accepted")
Check(ui.Back() And thermostat.Value() = -52 And changes = 2,"Back cancellation")
Tap(thermostat.X()+thermostat.Width()-2,thermostat.Y()+thermostat.Height()/2)
Check(thermostat.Value() = -47 And changes = 3,"Side increment")
count.SetRange(-2147483647-1,2147483647)
OpenPad(count)
For Local i:Int = 0 Until 10
	PressKey("2147483648"[i..i+1])
Next
PressKey("OK")
Check(ui.ActiveOverlay() = editor,"Positive overflow accepted")
PressKey("+/-")
PressKey("OK")
Check(count.Value() = -2147483647-1 And changes = 4,"Minimum integer")
count.SetRange(0,2000)
count.SetValue(250)
thermostat.SetDecimalValue(21.5)
ui.Present()
Print "Touch stepper entry: PASS"
?embedded
If Not touch.StartEvents() Then RuntimeError "Touch polling"
While True
	PollSystem()
	ui.Present()
	Delay(5)
Wend
?
