' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "lv_common.bmx"
Incbin "spleen3.ebf"
Incbin "spleen4.ebf"

' The dashboard uses its 5x8 zoom factor for both widget sizing and text.
' Resolve the two native-size font strikes at draw time to preserve those bounds.
Type TDashboardFont Extends TBitmapFont
	Field body:TBitmapFont
	Field title:TBitmapFont

	Method LineHeight:Int() Override
		Return 8
	End Method

	Method TextWidth:Int(text:String, scale:Int = 1) Override
		Return Spleen5x8Font().TextWidth(text,scale)
	End Method

	Method TextRowBounds(text:String, top:Int Var, bottom:Int Var) Override
		Spleen5x8Font().TextRowBounds(text,top,bottom)
	End Method

	Method DrawTextClipped:Int(target:TDisplayBuffer, text:String, x:Int,y:Int,color:UInt,scale:Int, ..
			cx:Int,cy:Int,cw:Int,ch:Int) Override
		Local face:TBitmapFont = body
		If scale = 4 Then face = title
		If scale <> 3 And scale <> 4 Then RuntimeError "Unexpected dashboard font size"
		Return face.DrawTextClipped(target,text,x,y,color,1,cx,cy,cw,ch)
	End Method
End Type

Function Measure(panel:TESP32RGBDisplay, smooth:Int, verify:Int, hashes:UInt[], boxes:Int[])
	Local frame:TDisplayBuffer = panel.CreateBuffer()
	frame.SetArcCacheBudget(4096)
	Local theme:TUITheme = TUIFrameBenchmark.CreateTheme()
	If smooth = 1 Or smooth = 4 Then
		Local face:TDashboardFont = New TDashboardFont
		face.body = TBitmapFont.Create(IncbinPtr("spleen3.ebf"), IncbinLen("spleen3.ebf"))
		face.title = TBitmapFont.Create(IncbinPtr("spleen4.ebf"), IncbinLen("spleen4.ebf"))
		If Not face.body Or Not face.title Then RuntimeError "Invalid coverage font"
		theme.SetFont(face,3)
	End If
	Local ui:TUIContext = TUIContext.CreateDisplayOnlyWithBuffer(frame,panel,theme)
	ui.Graphics().SetAntialiasing(smooth)
	Local scene:TUIFrameBenchmark = TUIFrameBenchmark.CreateWithContext(panel,frame,ui)
	Local n:Int
	RecordBounds(ui.Root(),boxes,n)
	If n <> 18 Then RuntimeError "Unexpected dashboard layout"
	For Local c:Int = 0 To 2
		scene.ConfigureCase(c)
		For Local sample:Int = -2 Until 7
			CollectObjects()
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local prepare:ULong, render:ULong, present:ULong, regions:Int, pixels:Long
			Local start:ULong = MonotonicMicroseconds()
			If verify Then ui.InvalidateAll()
			scene.ExecuteFrame(c,prepare,render,present,regions,pixels)
			Local elapsed:ULong = MonotonicMicroseconds()-start
			If c = 0 Or sample < 0 Then Continue
			Local idx:Int = c*7+sample
			Local hash:UInt = FrameHash(frame.Pixels(),frame.Size())
			If verify Then
				If hash <> hashes[idx] Then RuntimeError "Incremental/full mismatch"
			Else
				hashes[idx] = hash
				Print "AA,enabled="+smooth+",case="+scene.CaseName(c)+",sample="+sample+",pixels="+pixels+",prepare_us="+prepare+",render_us="+render+",total_us="+elapsed+",hash="+hash
				If c = 2 And sample = 6 And smooth <= 1 Then DumpFrame(frame.Pixels(),smooth)
			End If
		Next
	Next
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Expected double RGB scanout"
SetHardwareFills(False)
Local hashes:UInt[21], boxes:Int[72]
Local controlBounds:Int[72], softwareHashes:UInt[21]
For Local pass:Int = 0 To 3
	Local smooth:Int = pass
	If pass = 2 Then smooth = 3
	If pass = 3 Then smooth = 4
	SetHardwareFills(smooth = 4)
	Measure(panel,smooth,False,hashes,boxes)
	For Local i:Int = 0 Until 72
		If smooth = 0 Then controlBounds[i] = boxes[i]
		If controlBounds[i] <> boxes[i] Then RuntimeError "Widget bounds changed between modes"
	Next
	If smooth = 1 Then MemCopy(Varptr softwareHashes[0],Varptr hashes[0],21*4)
	If smooth = 4 Then
		If Not CompletedFills() Then RuntimeError "No hardware fills"
		For Local i:Int = 7 Until 21
			If softwareHashes[i] <> hashes[i] Then RuntimeError "Hardware fill mismatch"
		Next
		Print "PPA,verified,fills="+CompletedFills()
	End If
	Measure(panel,smooth,True,hashes,boxes)
Next
SetHardwareFills(False)
LVRun(panel,boxes,False,hashes,False,True)
LVRun(panel,boxes,True,hashes)
Print "COVERAGE,verified"
While True
	Delay(1000)
Wend
