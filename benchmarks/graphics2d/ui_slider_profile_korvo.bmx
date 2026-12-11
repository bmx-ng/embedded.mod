' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Framework BRL.StandardIO
Import BRL.System
Import BRL.SystemDefault
Import Embedded.UI.Interactive
Import Embedded.UI.Rotation
Import Embedded.Runtime.Memory
Import Embedded.System.Time
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import ESP32.Drivers.Displays.RGB
Import ESP32.Drivers.Touch.GT1151
Import "korvo_slider_copy.c"
Import "korvo_scanout_strip.c"

Extern "C"
	Function FrameHash:UInt(src:Byte Ptr, bytes:Int) = "korvo_frame_hash"
	Function Separate:Int(w:Int Ptr, h:Int Ptr, n:Int, width:Int, height:Int) = "korvo_slider_separate"
	Function CopyDamage(dst:Byte Ptr, src:Byte Ptr, pitch:Int, x:Int Ptr, y:Int Ptr, w:Int Ptr, h:Int Ptr, ..
		n:Int, left:Int, top:Int, right:Int, bottom:Int, useSeparate:Int) = "korvo_slider_copy"
End Extern

Const Samples:Int = 32
Global panel:TESP32RGBDisplay, controller:TGT1151Touch
Global referenceHash:UInt[3]
Global status:TUILabel, slider:TUISlider
Global callbackAt:ULong, callbackUs:ULong, serialUs:ULong, lastCallback:ULong, gapUs:ULong

Type TProfileTouch Extends TTouchDevice
	Field x:Int, y:Int, held:Int
	Field readUs:ULong
	Method Width:Int()
		Return 800
	End Method
	Method Height:Int()
		Return 480
	End Method
	Method PollContacts:Int()
		Local start:ULong = MonotonicMicroseconds()
		If controller.PollContacts() < 0 Then RuntimeError "Controller read"
		readUs = MonotonicMicroseconds() - start
		Return held
	End Method
	Method ContactId:Int(index:Int)
		Return 0
	End Method
	Method ContactX:Int(index:Int)
		Return x
	End Method
	Method ContactY:Int(index:Int)
		Return y
	End Method
End Type

Type TProfileUI Extends TUIContext
	Field renderStart:ULong, renderEnd:ULong, layoutUs:ULong
	Method Layout() Override
		Local start:ULong = MonotonicMicroseconds()
		Super.Layout()
		layoutUs :+ MonotonicMicroseconds() - start
	End Method
	Method Render:Int() Override
		renderStart = MonotonicMicroseconds()
		Local result:Int = Super.Render()
		renderEnd = MonotonicMicroseconds()
		Return result
	End Method
End Type

' Time the real PresentRegions call. Inspect submitted geometry outside its timer.
Type TProfileDisplay Extends TDisplay
	Field swapUs:ULong, pixels:Int, left:Int, right:Int, top:Int, bottom:Int
	Field copyPixels:Int, splitSwap:Int, submitUs:ULong, copyUs:ULong
	Method Width:Int()
		Return 800
	End Method
	Method Height:Int()
		Return 480
	End Method
	Method PreferredPixelFormat:Int()
		Return DisplayPixelFormatRGB565
	End Method
	Method Capabilities:Int()
		Return panel.Capabilities()
	End Method
	Method SetEnabled:Int(enabled:Int)
		Return panel.SetEnabled(enabled)
	End Method
	Method PresentPixels:Int(src:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, w:Int, h:Int)
		RuntimeError "Expected batched present"
	End Method
	Method PresentRegions:Int(source:TDisplayBuffer, x:Int Ptr, y:Int Ptr, w:Int Ptr, h:Int Ptr, n:Int)
		Local previous:Byte Ptr = source.Pixels()
		pixels = 0
		left = Width()
		top = Height()
		right = 0
		bottom = 0
		For Local i:Int = 0 Until n
			left = Min(left,x[i])
			top = Min(top,y[i])
			right = Max(right,x[i]+w[i])
			bottom = Max(bottom,y[i]+h[i])
			pixels :+ w[i]*h[i]
		Next
		Local useSeparate:Int = Separate(w,h,n,right-left,bottom-top)
		copyPixels = (right-left)*(bottom-top)
		If useSeparate Then copyPixels = pixels
		Local start:ULong = MonotonicMicroseconds()
		Local result:Int
		If splitSwap Then
			' These cases all submit the full scanout window to the RGB driver:
			' either full-frame damage, or a multi-region swap.
			If n = 1 And pixels <> Width()*Height() Then RuntimeError "Different swap window"
			result = panel.PresentPixelsDiscard(previous,source.Stride(),source.Format())
			Local swapped:ULong = MonotonicMicroseconds()
			submitUs = swapped-start
			If result > 0 Then CopyDamage(source.Pixels(),previous,source.Stride(),x,y,w,h,n,left,top,right,bottom,useSeparate)
			copyUs = MonotonicMicroseconds()-swapped
		Else
			result = panel.PresentRegions(source,x,y,w,h,n)
		End If
		swapUs = MonotonicMicroseconds()-start
		Return result
	End Method
End Type

Function Changed(widget:TUISlider)
	callbackAt = MonotonicMicroseconds()
	gapUs = callbackAt - lastCallback
	lastCallback = callbackAt
	Print "SLIDER,value=" + widget.Value() + ",ms=" + MilliSecs()
	serialUs = MonotonicMicroseconds()-callbackAt
	status.SetText("Value " + widget.Value() + " / 100")
	callbackUs = MonotonicMicroseconds()-callbackAt
End Function

Function Run(mode:Int, split:Int, checkFrames:Int = False)
	Local output:TProfileDisplay = New TProfileDisplay
	output.splitSwap = split
	Local ui:TProfileUI = New TProfileUI
	Local frame:TDisplayBuffer = panel.CreateBuffer()
	Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
	theme.SetFont(Spleen5x8Font(),4)
	ui.Initialize(TEmbedded2DContext.Create(frame,output),output,theme)
	Local touch:TProfileTouch = New TProfileTouch
	Local input:TUITouchInput = TUITouchInput.Attach(ui,touch)
	If Not input Or Not touch.StartEvents() Then RuntimeError "Replay device setup"
	status = ui.Root().Label("Value 0 / 100")
	Local cx:Int, cy:Int
	If mode = 2 Then
		Local row:TUIRow = ui.Root().Row()
		row.SetPaddingEdges(240,141,240,141)
		row.SetHeight(330)
		slider = row.Slider(0,100,0)
	Else
		Local group:TUIRotatedGroup = TUIRotatedGroup.Create(320,48,theme)
		group.SetSize(380,330)
		ui.Root().Add(group)
		slider = group.Root().Slider(0,100,0)
		If mode = 0 Then group.SetRotation(370)
	End If
	slider.SetSize(320,48)
	slider.Style().SetPaddingEdges(0,0,0,0)
	slider.OnChange(Changed)
	ui.Present()
	cx = 400
	cy = status.Y()+status.Height()+165
	If mode = 2 Then
		If slider.Width() <> 320 Or slider.Height() <> 48 Then RuntimeError "Direct slider geometry"
		cx = slider.X()+160
		cy = slider.Y()+24
	End If
	Print "MODE,id=" + mode + ",split=" + split + ",cx=" + cx + ",cy=" + cy
	Local report:Long[] = New Long[Samples*15]
	touch.held = 1
	For Local i:Int = -6 Until Samples
		Local value:Int = 20+i
		Local offset:Double = (value-50)*2.72
		If mode = 0 Then
			touch.x = Int(cx+offset*0.798635510+0.5)
			touch.y = Int(cy+offset*0.601815023+0.5)
		Else
			touch.x = Int(cx+offset+0.5)
			touch.y = cy
		End If
		ui.layoutUs = 0
		Local start:ULong = MonotonicMicroseconds()
		PollSystem()
		Local polled:ULong = MonotonicMicroseconds()
		If Not ui.Present() Then RuntimeError "Present failed"
		Local presented:ULong = MonotonicMicroseconds()
		Delay(5)
		Local finish:ULong = MonotonicMicroseconds()
		If slider.Value() <> value Or Not slider.Pressed() Then RuntimeError "Replay mismatch at " + i + " got " + slider.Value()
		If checkFrames Then
			Print "PIXELS,mode=" + mode + ",value=" + value + ",hash=" + FrameHash(frame.Pixels(),frame.Size())
			Continue
		End If
		If i < 0 Then Continue
		Local j:Int = i*15
		report[j] = gapUs
		report[j+1] = polled-start
		report[j+2] = touch.readUs
		report[j+3] = callbackUs
		report[j+4] = serialUs
		report[j+5] = ui.renderStart-polled
		report[j+6] = ui.renderEnd-ui.renderStart
		report[j+7] = ui.layoutUs
		report[j+8] = output.swapUs
		report[j+9] = finish-presented
		report[j+10] = finish-start
		report[j+11] = output.pixels
		report[j+12] = output.submitUs
		report[j+13] = output.copyUs
		report[j+14] = output.copyPixels
	Next
	touch.StopEvents()
	If checkFrames Then
		ui.Close()
		Return
	End If
	For Local i:Int = 0 Until Samples
		Local line:String = "FRAME," + mode + "," + split + "," + i
		For Local k:Int = 0 Until 15
			line :+ "," + report[i*15+k]
		Next
		Print line
	Next
	Local hash:UInt = FrameHash(frame.Pixels(),frame.Size())
	If split Then
		If referenceHash[mode] <> hash Then RuntimeError "Preserved framebuffer mismatch"
	Else
		referenceHash[mode] = hash
	End If
	Print "HASH,mode=" + mode + ",split=" + split + ",hash=" + hash
	ui.Close()
End Function

Delay(2000)
panel = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Or panel.FramebufferCount() <> 2 Then RuntimeError "Two scanout buffers required"
Local config:TGT1151Config = ESP32S31Korvo1GT1151Config()
config.orientation = panel.Orientation()
controller = TGT1151Touch.Create(config,False)
If Not controller Then RuntimeError "GT1151 init"
Print "FRAME,mode,split,sample,gap_us,poll_us,read_us,callback_us,print_us,dispatch_us,render_us,layout_us,present_us,delay_us,loop_us,dirty_pixels,submit_us,copy_us,copy_pixels"
For Local split:Int = 0 To 1
	For Local mode:Int = 0 To 2
		Run(mode,split)
		CollectObjects()
	Next
Next
For Local mode:Int = 0 To 1
	Run(mode,False,True)
	CollectObjects()
Next
Print "PROFILE,verified"
While True
	Delay(1000)
Wend
