' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"
Import Embedded.UI.Partial
Import Embedded.UI.Dashboard
Import Embedded.UI.Entry

Const ReferenceMode:Int = 0, FullMode:Int = 1, StripMode:Int = 2, AdaptiveMode:Int = 3

Function Measure(panel:TESP32RGBDisplay, mode:Int, hashes:UInt[], live:Int = False)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	Local theme:TUITheme = TUIFrameBenchmark.CreateTheme()
	Local ui:TUIContext
	Local storage:Byte Ptr
	If mode <= FullMode Then
		ui = TUIContext.CreateDisplayOnlyWithBuffer(target.back,target,theme)
	Else
		Local bytes:Int = target.back.Stride() * 24
		storage = AllocateStrip(bytes)
		If Not storage Or IsPSRAM(storage) Then RuntimeError "Missing SRAM workspace"
		If mode = AdaptiveMode Then
			ui = TPartialUIContext.CreateWithWorkspace(target,storage,bytes,theme)
		Else
			Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(),24,target.PreferredPixelFormat(),storage)
			ui = TPartialUIContext.CreateWithRenderer(TPartial2DRenderer.CreateWithBuffer(target,buffer),theme)
		End If
	End If
	If Not ui Then RuntimeError "UI creation failed"
	ui.Root().SetPaddingEdges(30,20,30,20)
	Local heading:TUISpanLabel = TUISpanLabel.Create(2)
	heading.SetSpan(0,"Station  ",Spleen5x8Font(),$ffffff,4)
	heading.SetSpan(1,"Sensors",Spleen5x8Font(),$8accff,2)
	ui.Root().Add(heading)
	Local widths:Int[] = [200,120,180]
	Local table:TUITable = TUITable.Create(3,widths,42)
	table.SetAlignment(1,TextAlignRight)
	table.SetCell(0,0,"Sensor")
	table.SetCell(0,1,"Reading")
	table.SetCell(0,2,"Status")
	table.SetCell(1,0,"Outdoor")
	table.SetCell(1,1,"19.8")
	table.SetCell(1,2,"Online")
	table.SetCell(2,0,"Indoor")
	table.SetCell(2,1,"22.4")
	table.SetCell(2,2,"Online")
	ui.Root().Add(table)
	Local frame:TUIDecoratedFrame = New TUIDecoratedFrame
	frame.SetDecoration(6,6,$202830,1,2,$5888aa)
	frame.SetSize(500,80)
	ui.Root().Add(frame)
	Local chart:TUISeriesChart = TUISeriesChart.Create(2,9,0,100)
	chart.SetSize(UILayoutAuto,UILayoutAuto)
	chart.SetSeriesColor(0,$55dd99)
	chart.SetSeriesColor(1,$ffab5c)
	For Local i:Int = 0 Until 12
		chart.Append(0,i*7)
		chart.Append(1,60)
	Next
	frame.Add(chart)
	Local field:TUITextField = TUITextField.Create(16,"Station 1")
	ui.Root().Add(field)
	Local matrix:TUIButtonMatrix = TUIButtonMatrix.Create(["1","2","3"],3)
	ui.Root().Add(matrix)
	Local sample:Int
	Repeat
		Select sample
			Case 1
				table.SetCell(1,1,"20.1")
			Case 2
				table.SetAlarm(1,True)
			Case 3
				table.SetAlarm(1,False)
			Case 4
				table.SetCell(1,1,"19.8")
			Case 5
				field.BeginEdit()
				field.Insert("2")
			Case 6
				field.Cancel()
		End Select
		If mode = ReferenceMode Then ui.InvalidateAll()
		Local dirty:Long
		For Local i:Int = 0 Until ui.invalidCount
			dirty :+ Long(ui.invalidX1[i]-ui.invalidX0[i])*(ui.invalidY1[i]-ui.invalidY0[i])
		Next
		Local allocations:UInt = ArenaAllocationCount()
		If mode <= FullMode Then
			If Not ui.Render() Then RuntimeError "Missing direct update"
		Else
			If ui.Present() <= 0 Then RuntimeError "Missing tile update"
		End If
		If ArenaAllocationCount() <> allocations And sample > 0 Then RuntimeError "Paint allocated"
		If panel.Present(target.back) <= 0 Then RuntimeError "Scanout swap failed"
		Local hash:UInt = FrameHash(target.back.Pixels(),target.back.Size())
		If mode = ReferenceMode Then
			hashes[sample] = hash
			If sample = 4 Or sample = 6 Then
				If hash <> hashes[0] Then RuntimeError "Initial screen did not restore"
			ElseIf sample And hash = hashes[0] Then
				RuntimeError "State did not change pixels"
			End If
			If sample = 2 And hash = hashes[1] Then RuntimeError "Missing alarm"
			If sample = 3 And hash <> hashes[1] Then RuntimeError "Alarm did not clear"
		ElseIf hash <> hashes[sample] Then
			RuntimeError "Sensor hash mismatch at mode "+mode+" sample "+sample+" got "+hash+" expected "+hashes[sample]
		End If
		If Not live Then Print "SENSOR,mode=" + mode + ",sample=" + sample + ",dirty=" + dirty + ",hash=" + hash
		sample :+ 1
		If live Then
			Delay(800)
			If sample = 7 Then sample = 1
		End If
	Until sample = 7
	If storage Then FreeStrip(storage)
End Function

Delay(2000)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[7]
For Local mode:Int = ReferenceMode To AdaptiveMode
	CollectObjects()
	Measure(panel,mode,hashes)
Next
Print "DASHBOARD,verified"
CollectObjects()
Measure(panel,AdaptiveMode,hashes,True)
