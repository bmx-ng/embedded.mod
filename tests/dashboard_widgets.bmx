SuperStrict
Framework BRL.StandardIO
Import Embedded.UI.Dashboard
Import Embedded.UI.Entry
Import Embedded.UI.Icons
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8

Function Check(ok:Int, message:String)
	If Not ok Then RuntimeError message
End Function

Global keySeen:Int = -1
Global input:TUITextField

Function KeyPressed(matrix:TUIButtonMatrix, index:Int)
	keySeen = index
	input.Insert(matrix.KeyLabel(index))
End Function

Local frame:TDisplayBuffer = TDisplayBuffer.Create(128,96,DisplayPixelFormatRGB888)
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
Local ui:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(frame,Null,theme)
Local table:TUITable = TUITable.Create(2,[48,48],18)
ui.Root().Add(table)
table.SetAlignment(1,TextAlignRight)
Check(table.SetCell(1,1,"12") And Not table.SetCell(2,1,"99"),"Table cell bounds")
ui.Render()
table.SetCell(1,1,"13")
Check(ui.invalidCount = 1 And ui.invalidX0[0] = table.X()+48 And ui.invalidX1[0]-ui.invalidX0[0] = 48 And ui.invalidY1[0]-ui.invalidY0[0] = 18,"Cell damage")
ui.Render()
table.SetCell(1,1,"13")
Check(ui.invalidCount = 0,"Unchanged cell damage")
table.SetAlarm(1,True)
Check(ui.invalidCount = 1 And ui.invalidX1[0]-ui.invalidX0[0] = 3,"Alarm damage")
ui.Render()

Local matrix:TUIButtonMatrix = TUIButtonMatrix.Create(["1","2","3","4","5"],3)
matrix._SetBounds(2,2,16,10)
input = TUITextField.Create(5,"ab")
input.BeginEdit()
matrix.OnKey(KeyPressed)
Check(matrix._ActivatePointer(7,2) And keySeen = 1 And input.Text() = "ab2","Uneven key boundaries")
Check(Not matrix._ActivatePointer(17,11),"Unused matrix slot")
matrix._AdjustFocused(1)
Check(matrix._ActivateFocused() And input.Text() = "ab23","Focused activation")
Check(Not input.Insert("xy") And Not input.Insert("~n"),"Field constraints")
input.Cancel()
Check(input.Text() = "ab","Cancel")
input.BeginEdit()
Local pair:String = Chr($d83d)+Chr($de03)
Check(input.Insert(pair),"Insert surrogate pair")
input.MoveCursor(-1)
Check(input.Insert("X") And input.Text() = "abX"+pair,"Cursor split a surrogate pair")
Check(input.DeleteForward() And input.Text() = "abX","Forward delete")
input.HandleKeyEvent(CreateEvent(EVENT_KEYDOWN,Null,KEY_BACKSPACE))
input.HandleKeyEvent(CreateEvent(EVENT_KEYCHAR,Null,Asc("Q")))
input.Accept()
Check(input.Text() = "abQ" And Not input.Insert("z"),"Physical key edit and accept")

Local g:TEmbedded2DContext = ui.Graphics()
Local ink:TDisplayBuffer = TDisplayBuffer.Create(3,3,DisplayPixelFormatRGB565)
ink.Clear($ffffff)
Local icon:TEmbeddedImage = TEmbeddedImage.FromRGB565Buffer(ink)
Local label:TUILabel = ui.Root().Label("A")
label.Style().SetPadding(0)
label.SetIcon(icon,True,2,$ff0000)
label.SetSize(32,10)
ui.Render()
Check(frame.Pixel(label.X()+7,label.Y()+4) = $ff0000,"Trailing tinted icon")
label.SetBorderEdges(TUIBorderEdges.Create(2,0,0,1,$00ff00))
ui.Render()
Check(frame.Pixel(label.X(),label.Y()) = $00ff00 And frame.Pixel(label.X()+15,label.Y()+9) = $00ff00,"Independent edges")

Local icons:TBitmapFont = TIconsFontAwesome6.Font()
Check(icons And icons.GlyphCount() = 12 And icons = TIconsFontAwesome6.Font(),"Icon subset")
Check(label.SetIconGlyph(icons,TIconsFontAwesome6.ICON_GEAR,True,2,$ff0000),"Set gear")
Check(Not label.SetIconGlyph(icons,"A") And Not label.SetIconGlyph(icons,TIconsFontAwesome6.ICON_GEAR+TIconsFontAwesome6.ICON_WIFI),"Invalid glyph")
label.SetBorderEdges(Null)
label.SetSize(32,24)
ui.Render()
Local iconRef:TDisplayBuffer = TDisplayBuffer.Create(24,24,DisplayPixelFormatRGB888)
iconRef.Clear(theme.screen.background)
icons.DrawText(iconRef,TIconsFontAwesome6.ICON_GEAR,0,0,$ff0000)
Local inkCount:Int
For Local y:Int = 0 Until 24
	For Local x:Int = 0 Until 24
		If iconRef.Pixel(x,y) <> theme.screen.background Then inkCount :+ 1
		Check(frame.Pixel(label.X()+7+x,label.Y()+y) = iconRef.Pixel(x,y),"Icon caption pixels")
	Next
Next
Check(inkCount > 0,"Empty icon")
label.SetSize(31,13)
label.SetIcon(icon,UIIconAbove,2,$ff0000)
ui.Render()
Check(frame.Pixel(label.X()+label.Width()/2,label.Y()+1) = $ff0000,"Image above text")
label.SetIcon(icon,UIIconBelow,2,$ff0000)
ui.Render()
Check(frame.Pixel(label.X()+label.Width()/2,label.Y()+11) = $ff0000,"Image below text")
label.SetSize(UILayoutAuto,UILayoutAuto)
label.SetIconGlyph(icons,TIconsFontAwesome6.ICON_GEAR,UIIconAbove,2,$ff0000,2)
Local iw:Int, ih:Int
label.PreferredSize(128,96,iw,ih)
Check(iw = 48 And ih = 58,"Scaled icon size")
label.SetText("")
label.PreferredSize(128,96,iw,ih)
Check(iw = 48 And ih = 48,"Icon only gap")
label.SetText("A")
label.SetSize(32,24)
label.SetIcon(Null)
Check(label._IconSpace("A") = 0,"Clear glyph")

Local spans:TUISpanLabel = TUISpanLabel.Create(2)
Check(spans.SetSpan(0,"X",Spleen5x8Font(),$ffffff,2),"First span")
Check(spans.SetSpan(1,"Y",Spleen5x8Font(),$ffffff) And Not spans.SetSpan(2,"Z",Spleen5x8Font(),0),"Span capacity")
Local expected:TDisplayBuffer = TDisplayBuffer.Create(32,20,DisplayPixelFormatRGB888)
Local reference:TEmbedded2DContext = TEmbedded2DContext.Create(expected)
reference.SetColorValue($ffffff)
reference.SetFont(Spleen5x8Font())
reference.DrawText("X",0,0,2)
reference.DrawText("Y",10,Spleen5x8Font().Ascent())
frame.Clear()
spans._SetBounds(0,0,32,20)
spans.Draw(g)
For Local y:Int = 0 Until 20
	For Local x:Int = 0 Until 32
		Check(frame.Pixel(x,y) = expected.Pixel(x,y),"Span baseline")
	Next
Next

Local chart:TUISeriesChart = TUISeriesChart.Create(2,3,0,100)
chart._SetBounds(0,0,11,11)
chart.SetSeriesColor(0,$ff0000)
chart.SetSeriesColor(1,$00ff00)
chart.Append(0,40)
chart.Append(0,0)
chart.Append(0,50)
chart.Append(0,120)
chart.Append(1,-100)
frame.Clear()
chart.Draw(g)
Check(frame.Pixel(0,10) = $ff0000 And frame.Pixel(5,5) = $ff0000 And frame.Pixel(10,0) = $ff0000 And frame.Pixel(10,10) = $00ff00,"Chart ring order or shared Y scale")

chart._SetBounds(0,0,32,20)
expected.Clear()
chart.Draw(reference)
frame.Clear()
For Local top:Int = 0 Until 20 Step 3
	g.SetViewport(0,top,32,3)
	chart.Draw(g)
Next
g.ResetViewport()
For Local y:Int = 0 Until 20
	For Local x:Int = 0 Until 32
		Check(frame.Pixel(x,y) = expected.Pixel(x,y),"Chart diagonal changed across a strip boundary")
	Next
Next

ui.InvalidateAll()
ui.Render()
Local before:TDisplayBuffer = TDisplayBuffer.Create(128,96,DisplayPixelFormatRGB888)
MemCopy(before.Pixels(),frame.Pixels(),Size_T(frame.Size()))
Local overlay:TUIDecoratedFrame = New TUIDecoratedFrame
overlay.SetDecoration(-4,5,$ff0011,1,2,$ffff00)
overlay.Card("Overlay")
Check(ui.ShowOverlay(overlay,8,8,54,40),"Decorated overlay")
ui.Render()
Check(frame.Pixel(8,42) = $ff0011,"Offset shadow")
Check(ui.DismissOverlay(),"Dismiss decorated overlay")
ui.Render()
For Local i:Int = 0 Until frame.Size()
	Check(frame.Pixels()[i] = before.Pixels()[i],"Shadow dismissal damage")
Next
Local damage:TEmbedded2DContext = TEmbedded2DContext.Create(TDisplayBuffer.Create(100,100,DisplayPixelFormatRGB565))
damage.SetDirtyTracking()
damage.InvalidateRect(0,0,100,60)
Local dx:Int,dy:Int,dw:Int,dh:Int
Check(damage.DirtyRect(dx,dy,dw,dh) And dh = 100,"Default damage promotion")
damage.SetDirtyFullThreshold(90)
damage.ResetDirty()
damage.InvalidateRect(0,0,100,60)
Check(damage.DirtyRect(dx,dy,dw,dh) And dh = 60,"Custom damage promotion")
damage.InvalidateRect(0,60,100,30)
Check(damage.DirtyRect(dx,dy,dw,dh) And dh = 100,"Custom damage limit")
Print "Dashboard widget tests: PASS"
