' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Shared SSD168x RAM addressing, SPI transport and refresh handling.
End Rem
Module Embedded.Drivers.Displays.SSD168x
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Drivers.Display.BWR
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Type TSSD168xConfig Extends TDisplayPanelConfig
	Rem
	bbdoc: Maximum wait for BUSY to clear during a full refresh, in milliseconds.
	End Rem
	Field refreshTimeoutMs:UInt = 60000

	Rem
	bbdoc: Keep a reference image for differential updates until DeepSleep().
	End Rem
	Field partialUpdates:Int
	Field partialMode:Byte = $fc
	Field partialBorder:Int = -1
	Field seedBothBanks:Int

	Rem
	bbdoc: Use RGB565 input and dedicate the second RAM bank to red ink.
	End Rem
	Field redPlane:Int
End Type

Type TSSD168xDisplay Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field busyPin:UInt
	Field columnByteOffset:Int
	Field displayWidth:Int
	Field displayHeight:Int
	Field refreshTimeoutMs:UInt
	Field initialization:TDisplayInitCommand[]
	Field initialized:Int
	Field enabled:Int
	Field errorMessage:String
	Field partialUpdates:Int
	Field partialMode:Byte = $fc
	Field partialBorder:Int = -1
	Field seedBothBanks:Int
	Field redPlane:Int
	Field packedRow:Byte[]
	Field referenceValid:Int
	Field powered:Int

	Public
	Function Configure:Int(display:TSSD168xDisplay, controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TSSD168xConfig)
		If Not display Or controller < 0 Or controller >= SPIControllerCount() Or Not config Then Return False
		If config.width <= 0 Or config.height <= 0 Or ..
				Not config.refreshTimeoutMs Then Return False
		If Not config.initialization Or config.columnOffset < 0 Or (config.columnOffset & 7) Or ..
				config.rowOffset Or config.inverted Then Return False
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Or Not GPIOIsValid(busyPin) Then Return False
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or chipSelectPin = busyPin Or ..
				dataCommandPin = resetPin Or dataCommandPin = busyPin Or resetPin = busyPin Then Return False
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.dataCommandPin = dataCommandPin
		display.resetPin = resetPin
		display.busyPin = busyPin
		display.columnByteOffset = config.columnOffset Shr 3
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.refreshTimeoutMs = config.refreshTimeoutMs
		If config.redPlane And config.partialUpdates Then Return False
		display.redPlane = config.redPlane
		If config.redPlane Then display.packedRow = New Byte[(config.width + 7) / 8]
		display.partialUpdates = config.partialUpdates
		display.partialMode = config.partialMode
		display.partialBorder = config.partialBorder
		display.seedBothBanks = config.seedBothBanks
		display.initialization = config.initialization
		If Not display.SetOrientation(config.orientation) Then Return False
		Return True
	End Function

	Rem
	bbdoc: Configures the GPIOs and SPI format. The panel wakes on presentation.
	returns: True when GPIO and SPI setup succeed.
	End Rem
	Method Initialize:Int()
		initialized = False
		referenceValid = False
		If Not GPIOInit(chipSelectPin) Or Not GPIOSetOutput(chipSelectPin) Or Not GPIOPut(chipSelectPin, True) Or ..
				Not GPIOInit(dataCommandPin) Or Not GPIOSetOutput(dataCommandPin) Or ..
				Not GPIOInit(resetPin) Or Not GPIOSetOutput(resetPin) Or Not GPIOPut(resetPin, True) Or ..
				Not GPIOInit(busyPin) Or Not GPIOSetInput(busyPin) Then Return False
		initialized = SPISetFormat(controller, 8, SPIClockPolarity0, SPIClockPhase0, SPIBitOrderMSBFirst)
		enabled = initialized
		Return initialized
	End Method

	Method Width:Int() Override
		Return displayWidth
	End Method

	Method Height:Int() Override
		Return displayHeight
	End Method

	Method PreferredPixelFormat:Int() Override
		If redPlane Then Return DisplayPixelFormatRGB565
		Return DisplayPixelFormatMono1
	End Method

	Method Capabilities:Int() Override
		If partialUpdates Then Return DisplayCapabilityPartialPresent
		Return 0
	End Method

	Rem
	bbdoc: Enables or disables future updates. The panel retains its current image.
	param: True to allow subsequent refreshes.
	returns: True if the display was initialized.
	End Rem
	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
		If Not enabled And (referenceValid Or powered) And DeepSleep() <= 0 Then Return False
		Self.enabled = enabled <> 0
		Return True
	End Method

	Rem
	bbdoc: Describes the last presentation failure.
	End Rem
	Method LastError:String()
		Return errorMessage
	End Method

	Rem
	bbdoc: Presents a physical rectangle from a complete raster.
	param: Pointer to the complete raster.
	param: Row stride in bytes.
	param: Mono1 for monochrome panels or RGB565 for three-colour panels.
	param: Requested left edge.
	param: Requested top edge.
	param: Requested width.
	param: Requested height.
	returns: True on success, or a DisplayError value.
	about: The first frame and full-screen requests always use a full refresh.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int) Override
		errorMessage = ""
		If Not initialized Or Not enabled Or Not pixels Or stride < (displayWidth + 7) / 8 Or ..
				width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> PreferredPixelFormat() Then Return DisplayErrorUnsupportedFormat
		If redPlane And stride < displayWidth * 2 Then Return DisplayErrorInvalidArgument
		Local x0:Int = Max(0, x)
		Local y0:Int = Max(0, y)
		Local x1:Int = Int(Min(Long(displayWidth), Long(x) + width))
		Local y1:Int = Int(Min(Long(displayHeight), Long(y) + height))
		If x1 <= x0 Or y1 <= y0 Then Return True

		Local differential:Int = referenceValid And (x0 Or y0 Or x1 < displayWidth Or y1 < displayHeight)
		referenceValid = False
		If Not differential Then
			x0 = 0
			y0 = 0
			x1 = displayWidth
			y1 = displayHeight
			If Not PowerOff() Or Not ResetAndConfigure() Then Return Fail("reset or panel setup failed")
		End If
		If differential And partialBorder >= 0 Then
			If Not CommandByte($3c, Byte(partialBorder)) Then Return Fail("partial border setup failed")
		End If
		' Expand outwards to whole bytes in the retained framebuffer.
		Local firstByte:Int = x0 Shr 3
		Local lastByte:Int = (x1 - 1) Shr 3
		Local columns:Byte[] = [Byte(firstByte + columnByteOffset), Byte(lastByte + columnByteOffset)]
		Local rows:Byte[] = [Byte(y0), Byte(y0 Shr 8), Byte(y1 - 1), Byte((y1 - 1) Shr 8)]
		If Not Command($44, Varptr columns[0], 2) Or Not Command($45, Varptr rows[0], 4) Then Return Fail("RAM window failed")
		Local start:Byte Ptr = pixels + Size_T(y0) * stride + firstByte
		Local rowBytes:Int = lastByte - firstByte + 1
		If Not WriteImage($24, start, stride, firstByte, y0, rowBytes, y1 - y0) Then Return Fail("image transfer failed")

		' Bank $26 stores either the red image or a monochrome reference.
		If redPlane Or (partialUpdates And seedBothBanks And Not differential) Then
			If Not WriteImage($26, start, stride, firstByte, y0, rowBytes, y1 - y0) Then Return Fail("second RAM bank transfer failed")
		End If

		Local mode:Byte = $f7
		If differential Then
			' Use both RAM banks with the controller's built-in differential waveform.
			Local options:Byte[2]
			If Not Command($21, Varptr options[0], 2) Then Return Fail("RAM selection failed")
			mode = partialMode
			' Bits 1 and 0 shut down the analogue supply and oscillator.
			powered = (mode & 3) <> 3
		End If
		If Not CommandByte($22, mode) Or Not Command($20) Then Return Fail("refresh command failed")
		If Not WaitIdle(refreshTimeoutMs, True) Then Return Fail("refresh BUSY signal missing or timed out")
		If Not partialUpdates Then Return DeepSleep()

		' Both banks must match the visible image before the next change.
		If Not WriteImage($26, start, stride, firstByte, y0, rowBytes, y1 - y0) Or ..
				Not WriteImage($24, start, stride, firstByte, y0, rowBytes, y1 - y0) Then Return Fail("reference transfer failed")
		referenceValid = True
		Return True
	End Method

	Rem
	bbdoc: Power down and discard the reference. The next update refreshes the full panel.
	End Rem
	Method DeepSleep:Int()
		If Not initialized Then Return DisplayErrorInvalidArgument
		referenceValid = False
		If Not PowerOff() Or Not CommandByte($10, $01) Then Return Fail("panel sleep failed")
		SleepMilliseconds(100)
		Return True
	End Method

	Rem
	bbdoc: Combine dirty rectangles into one bounding window and one refresh.
	End Rem
	Method PresentRegions:Int(buffer:TDisplayBuffer, x:Int Ptr, y:Int Ptr, ..
			width:Int Ptr, height:Int Ptr, count:Int) Override
		If Not x Or Not y Or Not width Or Not height Or count <= 0 Then Return DisplayErrorInvalidArgument
		If Not buffer Or buffer.Width() < displayWidth Or buffer.Height() < displayHeight Then Return DisplayErrorInvalidArgument
		Local left:Int = displayWidth, top:Int = displayHeight, right:Int, bottom:Int
		For Local i:Int = 0 Until count
			If width[i] <= 0 Or height[i] <= 0 Then Return DisplayErrorInvalidArgument
			Local x1:Int = Int(Min(Long(displayWidth), Long(x[i]) + width[i]))
			Local y1:Int = Int(Min(Long(displayHeight), Long(y[i]) + height[i]))
			If x[i] >= displayWidth Or y[i] >= displayHeight Or x1 <= 0 Or y1 <= 0 Then Continue
			left = Min(left, Max(0, x[i]))
			top = Min(top, Max(0, y[i]))
			right = Max(right, x1)
			bottom = Max(bottom, y1)
		Next
		If right <= left Or bottom <= top Then Return True
		Return PresentRegion(buffer, left, top, right - left, bottom - top)
	End Method

	Private
	Method PowerOff:Int()
		If Not powered Then Return True
		If Not CommandByte($22, $83) Or Not Command($20) Or Not WaitIdle(5000) Then Return False
		powered = False
		Return True
	End Method

	Method ResetAndConfigure:Int()
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(100)
		If Not GPIOPut(resetPin, False) Then Return False
		SleepMicroseconds(2000)
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(100)
		If Not WaitIdle(5000) Or Not Command($12) Or Not WaitIdle(5000) Then Return False

		For Local entry:TDisplayInitCommand = EachIn initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local parameters:Byte Ptr
			If entry.parameters.length Then parameters = Varptr entry.parameters[0]
			If Not Command(entry.command, parameters, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Return True
	End Method

	Method WriteImage:Int(bank:Byte, pixels:Byte Ptr, stride:Int, column:Int, row:Int, rowBytes:Int, rowCount:Int)
		Local address:Byte[] = [Byte(row), Byte(row Shr 8)]
		If Not CommandByte($4e, Byte(column + columnByteOffset)) Or Not Command($4f, Varptr address[0], 2) Then Return False
		If Not BeginCommand(bank) Then Return False
		' Mono1 already matches RAM: 1 is white, leftmost pixel in bit 7.
		Local ok:Int = True
		For Local y:Int = 0 Until rowCount
			Local source:Byte Ptr = pixels + Size_T(y) * stride
			If redPlane Then
				' Full rows only. Pad the last byte with white, without reading past the raster.
				For Local i:Int = 0 Until rowBytes
					Local packed:Int = 0
					For Local bit:Int = 0 Until 8
						Local ink:Int = 1
						If i * 8 + bit < displayWidth Then
							ink = BWRPaletteIndex(source)
							source :+ 2
						End If
						If (bank = $24 And ink = 1) Or (bank = $26 And ink = 2) Then packed :| $80 Shr bit
					Next
					packedRow[i] = Byte(packed)
				Next
				source = Varptr packedRow[0]
			End If
			If SPIWriteBlocking(controller, source, rowBytes) <> rowBytes Then
				ok = False
				Exit
			End If
		Next
		GPIOPut(chipSelectPin, True)
		Return ok
	End Method

	' Keep CS asserted across the opcode and its data, as in the WeAct example.
	Method BeginCommand:Int(opcode:Byte)
		If Not GPIOPut(dataCommandPin, False) Or Not GPIOPut(chipSelectPin, False) Then Return False
		If SPIWriteBlocking(controller, Varptr opcode, 1) <> 1 Or Not GPIOPut(dataCommandPin, True) Then
			GPIOPut(chipSelectPin, True)
			Return False
		End If
		Return True
	End Method

	Method Command:Int(opcode:Byte, parameters:Byte Ptr = Null, count:Int = 0)
		If Not BeginCommand(opcode) Then Return False
		Local ok:Int = True
		If count Then ok = SPIWriteBlocking(controller, parameters, count) = count
		GPIOPut(chipSelectPin, True)
		Return ok
	End Method

	Method CommandByte:Int(opcode:Byte, parameter:Byte)
		Return Command(opcode, Varptr parameter, 1)
	End Method

	Method WaitIdle:Int(timeout:UInt, requireBusy:Int = False)
		Local started:ULong = MonotonicMilliseconds()
		If requireBusy Then
			While Not GPIOGet(busyPin)
				If MonotonicMilliseconds() - started >= 1000 Then Return False
				SleepMilliseconds(5)
			Wend
		Else
			SleepMilliseconds(20)
		End If
		While GPIOGet(busyPin)
			Local elapsed:ULong = MonotonicMilliseconds() - started
			If elapsed >= timeout Then Return False
			' At 100 Hz the ESP32 runtime busy-waits for 10 ms sleeps.
			' Let the idle task run during long refreshes without slowing short updates.
			If elapsed >= 1000 Then
				SleepMilliseconds(25)
			Else
				SleepMilliseconds(10)
			End If
		Wend
		Return True
	End Method

	Method Fail:Int(message:String)
		errorMessage = message
		Return DisplayErrorGeneric
	End Method
End Type
?
