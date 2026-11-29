' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"

Delay 3000
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local hashes:UInt[] = New UInt[UIFrameBenchmarkCaseCount * UIFrameBenchmarkSamples]
Local damage:Long[] = New Long[hashes.Length]
Run(panel, 0, 0, hashes, damage)
CollectObjects()
Run(panel, 48, 1, hashes, damage)
CollectObjects()
Run(panel, 0, 2, hashes, damage)
Print "KORVO,done"
While True
	Delay 1000
Wend
