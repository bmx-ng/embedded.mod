' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "lv_common.bmx"

Delay 3000
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Expected two scanout buffers"
Local hashes:UInt[] = New UInt[21], damage:Long[] = New Long[21]
If ProfileInstalled() Then
	SetHardwareFills(False)
	Local layout:TUIFrameBenchmark = TUIFrameBenchmark.Create(panel, panel.CreateBuffer())
	Local boxes:Int[] = New Int[18*4], boxCount:Int
	RecordBounds(layout.ui.Root(), boxes, boxCount)
	If boxCount <> 18 Then RuntimeError "Unexpected widget count"
	Local lvHashes:UInt[] = New UInt[21]
	For Local enabled:Int = 0 To 1
		EnableProbes(enabled)
		Print "PROBES,enabled=" + enabled
		Run(panel, 0, enabled, hashes, damage, Null, True, 4096)
		LVRun(panel, boxes, False, lvHashes)
		LVRun(panel, boxes, True, lvHashes)
		Print "LVGL,verified"
		CollectObjects()
	Next
Else
	For Local pass:Int = 0 To 1
		Local enabled:Int = pass = 0
		SetHardwareFills(enabled)
		Print "FILLS,enabled=" + enabled
		Run(panel, 0, pass, hashes, damage, Null, True, 4096)
		Print "FILLS,completed=" + CompletedFills()
		If enabled And CompletedFills() = 0 Then RuntimeError "PPA completed no fills"
		CollectObjects()
	Next
	Local scene:TUIFrameBenchmark = TUIFrameBenchmark.Create(panel, panel.CreateBuffer())
	Local bounds:Int[] = New Int[18*4], index:Int
	RecordBounds(scene.ui.Root(), bounds, index)
	If index <> 18 Then RuntimeError "Unexpected widget count"
	LVRun(panel, bounds, False, hashes, True)
	LVRun(panel, bounds, True, hashes)
	Print "LVGL,verified"
End If
Print "KORVO,done"
While True
	Delay 1000
Wend
