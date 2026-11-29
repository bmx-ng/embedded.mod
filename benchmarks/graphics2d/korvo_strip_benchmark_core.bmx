' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Import BRL.StandardIO
Import ESP32.Drivers.Displays.RGB
Import Embedded.Graphics2D.Partial
Import "ui_frame_benchmark_core.bmx"
Import "korvo_scanout_strip.c"

Extern "C"
	Function AllocateStrip:Byte Ptr(bytes:Int) = "korvo_allocate_strip"
	Function FreeStrip(pixels:Byte Ptr) = "korvo_free_strip"
	Function IsPSRAM:Int(pixels:Byte Ptr) = "korvo_is_psram"
	Function CopyStrip(dst:Byte Ptr, dstStride:Int, src:Byte Ptr, srcStride:Int, rowBytes:Int, rows:Int) = "korvo_copy_strip"
	Function FrameHash:UInt(pixels:Byte Ptr, bytes:Int) = "korvo_frame_hash"
End Extern

Type TScanoutTarget Extends TDisplay
	Field panel:TESP32RGBDisplay
	Field back:TDisplayBuffer
	Field swaps:Int, copies:Int, copiedBytes:Int
	Field copyUs:ULong

	Method Width:Int()
		Return back.Width()
	End Method
	Method Height:Int()
		Return back.Height()
	End Method
	Method PreferredPixelFormat:Int()
		Return DisplayPixelFormatRGB565
	End Method
	Method Capabilities:Int()
		Return DisplayCapabilityLocalPresent | DisplayCapabilityPartialPresent
	End Method
	Method SetEnabled:Int(enabled:Int)
		Return panel.SetEnabled(enabled)
	End Method
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int)
		RuntimeError "Unexpected unbatched scanout swap"
	End Method
	Method PresentLocalPixels:Int(src:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int)
		If format <> back.Format() Or Not src Or width <= 0 Or height <= 0 Or stride < width * 2 Or ..
				x < 0 Or y < 0 Or x > Width() - width Or y > Height() - height Then Return DisplayErrorInvalidArgument
		Local pitch:Int = back.Stride()
		Local dst:Byte Ptr = back.Pixels() + y * pitch + x * 2
		Local start:ULong = MonotonicMicroseconds()
		CopyStrip(dst, pitch, src, stride, width * 2, height)
		copyUs :+ MonotonicMicroseconds() - start
		copies :+ 1
		copiedBytes :+ width * height * 2
		Return True
	End Method
	Method PresentRegions:Int(source:TDisplayBuffer, x:Int Ptr, y:Int Ptr, widths:Int Ptr, heights:Int Ptr, count:Int)
		' The strip canvas has already copied its damage into this back buffer.
		Local result:Int = panel.PresentRegions(back, x, y, widths, heights, count)
		If result > 0 Then swaps :+ 1
		Return result
	End Method
End Type

Type TScanoutStripUI Extends TUIContext Implements IEmbedded2DScene
	Field renderer:TPartial2DRenderer

	Method Render:Int() Override
		If Not renderer Then Return Super.Render()
		If layoutPending Then Layout()
		If Not invalidCount Then Return False
		graphics.SetDirtyTracking(False)
		For Local i:Int = 0 Until invalidCount
			If renderer.PresentRegion(Self, invalidX0[i], invalidY0[i], invalidX1[i] - invalidX0[i], ..
					invalidY1[i] - invalidY0[i]) <= 0 Then RuntimeError "Strip replay or copy failed"
		Next
		graphics.SetDirtyTracking(True)
		For Local i:Int = 0 Until invalidCount
			graphics.InvalidateRect(invalidX0[i], invalidY0[i], invalidX1[i] - invalidX0[i], invalidY1[i] - invalidY0[i])
		Next
		invalidCount = 0
		Return True
	End Method
End Type

' Optional instrumentation supplied by the two-case profile launcher.
Type TScanoutProbe Abstract
	Method Wrap:TDisplayBuffer(frame:TDisplayBuffer) Abstract
	Method CreateUI:TScanoutStripUI() Abstract
	Method Reset() Abstract
	Method Report:String() Abstract
End Type

Function Run(panel:TESP32RGBDisplay, rows:Int, mode:Int, hashes:UInt[], damage:Long[], probe:TScanoutProbe = Null, focused:Int = False, arcCacheBytes:Int = 0)
	Local target:TScanoutTarget = New TScanoutTarget
	target.panel = panel
	target.back = panel.CreateBuffer()
	If Not IsPSRAM(target.back.Pixels()) Then RuntimeError "Back buffer outside PSRAM"
	Local storage:Byte Ptr
	Local bench:TUIFrameBenchmark
	Local buffer:TDisplayBuffer = target.back
	If rows Then
		storage = AllocateStrip(rows * target.back.Stride())
		If Not storage Or IsPSRAM(storage) Then RuntimeError "Internal strip allocation failed"
		buffer = TDisplayBuffer.CreateExternal(target.Width(), rows, target.PreferredPixelFormat(), storage)
	End If
	buffer.SetArcCacheBudget(arcCacheBytes)
	If rows Or probe Then
		Local ui:TScanoutStripUI
		If probe Then
			buffer = probe.Wrap(buffer)
			ui = probe.CreateUI()
		Else
			ui = New TScanoutStripUI
		End If
		Local context:TEmbedded2DContext
		If rows Then
			ui.renderer = TPartial2DRenderer.CreateWithBuffer(target, buffer)
			If Not ui.renderer Then RuntimeError "Strip renderer unavailable"
			context = ui.renderer.Graphics()
		Else
			context = TEmbedded2DContext.Create(buffer, target)
		End If
		ui.Initialize(context, target, TUIFrameBenchmark.CreateTheme())
		bench = TUIFrameBenchmark.CreateWithContext(target, target.back, ui)
	Else
		bench = TUIFrameBenchmark.Create(target, target.back)
	End If
	If Not bench Then RuntimeError "Dashboard initialization failed"
	Print "MODE,run=" + mode + ",strip_rows=" + rows + ",strip_bytes=" + rows * target.back.Stride() + ",arc_cache_bytes=" + arcCacheBytes
	For Local c:Int = 0 Until UIFrameBenchmarkCaseCount
		If focused And c > 2 Then Exit
		bench.ConfigureCase(c)
		For Local sample:Int = -UIFrameBenchmarkWarmups Until UIFrameBenchmarkSamples
			CollectObjects()
			target.swaps = 0
			target.copies = 0
			target.copyUs = 0
			target.copiedBytes = 0
			If probe Then probe.Reset()
			If Not panel.WaitVSync() Then RuntimeError "VSYNC timeout"
			Local prepareUs:ULong, renderUs:ULong, presentUs:ULong, regions:Int, pixels:Long
			Local start:ULong = MonotonicMicroseconds()
			bench.ExecuteFrame(c, prepareUs, renderUs, presentUs, regions, pixels)
			Local elapsed:ULong = MonotonicMicroseconds() - start
			If target.swaps <> 1 Then RuntimeError "Expected one swap per update"
			' Keep the status prelude so dashboard state matches the ten-case suite.
			If sample < 0 Or (focused And c = 0) Then Continue
			Local slot:Int = c * UIFrameBenchmarkSamples + sample
			Local hash:UInt = FrameHash(target.back.Pixels(), target.back.Size())
			If mode = 0 Then
				hashes[slot] = hash
				damage[slot] = pixels
			Else If hash <> hashes[slot] Or pixels <> damage[slot] Then
				RuntimeError "Dashboard mismatch in " + bench.CaseName(c) + " sample " + sample
			End If
			Local details:String
			If probe Then details = probe.Report()
			Print "FRAME,case=" + bench.CaseName(c) + ",sample=" + sample + ",regions=" + regions + ",pixels=" + pixels + ..
				",prepare_us=" + prepareUs + ",render_us=" + renderUs + ",copy_us=" + target.copyUs + ..
				",present_us=" + presentUs + ",total_us=" + elapsed + ",copies=" + target.copies + ..
				",copy_bytes=" + target.copiedBytes + ",swaps=" + target.swaps + ",hash=" + hash + details
		Next
	Next
	If storage Then FreeStrip(storage)
End Function
