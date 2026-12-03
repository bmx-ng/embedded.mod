' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import ESP32.Drivers.Displays.RGB
Import Embedded.Runtime.Memory
Import "graphics2d_benchmark_core.bmx"
Import "ui_frame_benchmark_core.bmx"

Function RunScanout:UInt(count:Int)
	Local config:TESP32RGBDisplayConfig = ESP32S31Korvo1ST7262Config()
	config.framebufferCount = count
	Local display:TESP32RGBDisplay = TESP32RGBDisplay.Create(config)
	If Not display Then RuntimeError "RGB initialization failed: " + RGBDisplayLastError()
	If display.FramebufferCount() <> count Then RuntimeError "Unexpected framebuffer count"
	Local frame:TDisplayBuffer = display.CreateBuffer()
	If Not frame Then RuntimeError "Scanout framebuffer unavailable"
	Print "KORVO,buffers=" + count + ",scanout_bytes=" + count * frame.Size() + ",pixel_clock_hz=" + config.pixelClockHz
	If Not display.WaitVSync() Then RuntimeError "VSYNC unavailable"
	Local started:ULong = MonotonicMicroseconds()
	For Local i:Int = 0 Until 16
		If Not display.WaitVSync() Then RuntimeError "VSYNC timed out"
	Next
	Local elapsed:ULong = MonotonicMicroseconds() - started
	Print "VSYNC,intervals=16,total_us=" + elapsed
	Local graphics:TGraphics2DBenchmark = TGraphics2DBenchmark.CreateWithBuffer(frame)
	If Not graphics Then RuntimeError "Graphics2D benchmark initialization failed"
	graphics.RunPresentationSuite(display)
	Local dashboard:TUIFrameBenchmark = TUIFrameBenchmark.Create(display, frame)
	If Not dashboard Then RuntimeError "UI benchmark initialization failed"
	dashboard.collectBeforeFrame = True
	dashboard.RunSuite()
	Local hash:UInt = graphics.FrameChecksum()
	Print "DASHBOARD,buffers=" + count + ",checksum=" + hash
	If count = 1 Then display.Close()
	Return hash
End Function

Delay 3000
Local liveHash:UInt = RunScanout(1)
CollectObjects()
If RunScanout(2) <> liveHash Then RuntimeError "Dashboard framebuffer mismatch"
Print "KORVO,done"
While True
	Delay 1000
Wend
