SuperStrict
Framework BRL.StandardIO
Import BRL.System
Import BRL.SystemDefault
Import Embedded.UI.Interactive
Import Embedded.UI.Icons
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import ESP32.Drivers.Displays.RGB
Import ESP32.Drivers.Touch.GT1151

Global status:TUILabel
Global selected:TUIButton
Function SelectIcon(button:TUIButton)
	selected = button
	status.SetText(button.Text())
	status.SetIconGlyph(TIconsFontAwesome6.Font(),button.GetIconGlyph(),False,12,$50e0c0)
End Function

Delay(1800)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Then RuntimeError "Korvo panel"
Local cfg:TGT1151Config = ESP32S31Korvo1GT1151Config()
cfg.orientation = panel.Orientation()
Local touch:TTouchDevice = TGT1151Touch.Create(cfg,False)
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
theme.SetFont(Spleen5x8Font(),3)
Local ui:TUIContext = TUIContext.Create(panel,theme)
Local input:TUITouchInput = TUITouchInput.Attach(ui,touch)
If Not input Then RuntimeError "Touch binding"
Local captions:String[] = ["Home","Settings","Alerts","Wi-Fi","Battery","Volume","Clock","Temperature","Info","Back","Cancel","Apply"]
Local glyphs:String[] = [TIconsFontAwesome6.ICON_HOUSE,TIconsFontAwesome6.ICON_GEAR,TIconsFontAwesome6.ICON_BELL, ..
	TIconsFontAwesome6.ICON_WIFI,TIconsFontAwesome6.ICON_BATTERY_FULL,TIconsFontAwesome6.ICON_VOLUME_HIGH, ..
	TIconsFontAwesome6.ICON_CLOCK,TIconsFontAwesome6.ICON_TEMPERATURE_HALF,TIconsFontAwesome6.ICON_CIRCLE_INFO, ..
	TIconsFontAwesome6.ICON_ARROW_LEFT,TIconsFontAwesome6.ICON_XMARK,TIconsFontAwesome6.ICON_CHECK]
Local form:TUIColumn = ui.Root()
form.SetPaddingEdges(28,32,28,0)
form.SetGap(12)
status = form.Label("Tap an icon")
status.SetHeight(40)
Local first:TUIButton
For Local y:Int = 0 Until 4
	Local row:TUIRow = form.Row()
	row.SetHeight(80)
	row.SetGap(12)
	For Local x:Int = 0 Until 3
		Local i:Int = y*3+x
		Local button:TUIButton = row.Button(captions[i])
		button.SetWidth(240)
		button.SetHeight(80)
		If Not button.SetIconGlyph(TIconsFontAwesome6.Font(),glyphs[i],False,12) Then RuntimeError "Missing icon"
		button.OnClick(SelectIcon)
		If i = 0 Then first = button
	Next
Next
ui.Present()
Local nx:Int = (first.X()+first.Width()/2)*10000/(panel.Width()-1)
Local ny:Int = (first.Y()+first.Height()/2)*10000/(panel.Height()-1)
input.HandleEvent(CreateEvent(EVENT_TOUCHDOWN,touch,0,0,nx,ny))
ui.Present()
input.HandleEvent(CreateEvent(EVENT_TOUCHUP,touch,0,0,nx,ny))
ui.Present()
If selected <> first Or status.GetIconGlyph() <> TIconsFontAwesome6.ICON_HOUSE Then RuntimeError "Icon selection"
Print "Icon font: PASS"
If Not touch.StartEvents() Then RuntimeError "Touch polling"
While True
	PollSystem()
	ui.Present()
	Delay(5)
Wend
