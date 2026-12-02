' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: JD79660-family four-colour e-paper over portable SPI.
about: Presentation converts RGB565 to black, white, yellow or red and
performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.JD79660
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Type TJD79660Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Maximum wait for BUSY to clear during a full refresh, in milliseconds.
	End Rem
	Field refreshTimeoutMs:UInt = 60000

	Rem
	bbdoc: Waveshare 1.54-inch e-Paper Module (G), V1, 200x200.
	End Rem
	Function Waveshare154G:TJD79660Config()
		Local config:TJD79660Config = New TJD79660Config
		config.width = 200
		config.height = 200
		config.recommendedBusHz = 2000000
		' Panel register values from the Waveshare V1 reference, EPD_1in54g.
		config.initialization = [..
			TDisplayInitCommand.Create($4d, [Byte($78)]), ..
			TDisplayInitCommand.Create($00, [Byte($0f), Byte($29)]), ..
			TDisplayInitCommand.Create($06, [Byte($0d), Byte($12), Byte($30), Byte($20), Byte($19), Byte($2a), Byte($22)]), ..
			TDisplayInitCommand.Create($50, [Byte($37)]), ..
			TDisplayInitCommand.Create($61, [Byte($00), Byte($c8), Byte($00), Byte($c8)]), ..
			TDisplayInitCommand.Create($e9, [Byte($01)]), ..
			TDisplayInitCommand.Create($30, [Byte($08)])]
		Return config
	End Function
End Type

Type TJD79660Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field busyPin:UInt
	Field displayWidth:Int
	Field displayHeight:Int
	Field refreshTimeoutMs:UInt
	Field initialization:TDisplayInitCommand[]
	Field transfer:Byte[512]
	Field initialized:Int
	Field enabled:Int
	Field errorMessage:String

	Public
	Rem
	bbdoc: Describes a display on a configured SPI bus.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Active-low BUSY input GPIO.
	param: Panel configuration. Width must be a multiple of four pixels.
	returns: The display or Null for invalid settings.
	End Rem
	Function Create:TJD79660Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TJD79660Config)
		If controller < 0 Or controller >= SPIControllerCount() Or Not config Then Return Null
		If config.width <= 0 Or (config.width & 3) Or config.height <= 0 Or ..
				config.width > 65535 Or config.height > 65535 Or Not config.refreshTimeoutMs Then Return Null
		If config.columnOffset Or config.rowOffset Or config.inverted Then Return Null
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Or Not GPIOIsValid(busyPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or chipSelectPin = busyPin Or ..
				dataCommandPin = resetPin Or dataCommandPin = busyPin Or resetPin = busyPin Then Return Null
		Local display:TJD79660Display = New TJD79660Display
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.dataCommandPin = dataCommandPin
		display.resetPin = resetPin
		display.busyPin = busyPin
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.refreshTimeoutMs = config.refreshTimeoutMs
		display.initialization = config.initialization
		If Not display.SetOrientation(config.orientation) Then Return Null
		Return display
	End Function

	Rem
	bbdoc: Configures the GPIOs and SPI format. The panel wakes on presentation.
	returns: True when GPIO and SPI setup succeed.
	End Rem
	Method Initialize:Int()
		initialized = False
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
		Return DisplayPixelFormatRGB565
	End Method

	Method Capabilities:Int() Override
		Return 0 ' Each presentation performs a full refresh.
	End Method

	Rem
	bbdoc: Enables or disables future updates. The panel retains its current image.
	param: True to allow subsequent refreshes.
	returns: True if the display was initialized.
	End Rem
	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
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
	bbdoc: Refreshes the entire panel from the supplied RGB565 raster.
	param: Pointer to the complete raster.
	param: Row stride in bytes.
	param: Pixel format, which must be DisplayPixelFormatRGB565.
	param: Requested left edge.
	param: Requested top edge.
	param: Requested width.
	param: Requested height.
	returns: True on success, or a DisplayError value.
	about: The refresh uses the panel's waveform and may take tens of seconds.
	Any requested region results in a complete refresh.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int) Override
		errorMessage = ""
		If Not initialized Or Not enabled Or Not pixels Or stride < displayWidth * 2 Or ..
				width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatRGB565 Then Return DisplayErrorUnsupportedFormat
		If Not ResetAndConfigure() Then Return Fail("reset or panel setup failed")
		If Not Command($04) Or Not WaitIdle(5000) Then Return Fail("power-on did not complete")
		If Not WriteImage(pixels, stride) Or Not CommandByte($12, $00) Then
			If GPIOGet(busyPin) Then PowerDown()
			Return Fail("image transfer or refresh command failed")
		End If
		If Not WaitIdle(refreshTimeoutMs, True) Then Return Fail("refresh BUSY signal missing or timed out")
		If Not PowerDown() Then Return Fail("panel refreshed but could not enter sleep")
		Return True
	End Method

	Rem
	bbdoc: Presents all dirty rectangles in a single full refresh.
	param: The complete RGB565 raster.
	param: Requested left edges.
	param: Requested top edges.
	param: Requested widths.
	param: Requested heights.
	param: Number of requested rectangles.
	returns: True on success, or a DisplayError value.
	End Rem
	Method PresentRegions:Int(buffer:TDisplayBuffer, x:Int Ptr, y:Int Ptr, ..
			width:Int Ptr, height:Int Ptr, count:Int) Override
		If Not x Or Not y Or Not width Or Not height Or count <= 0 Then Return DisplayErrorInvalidArgument
		Return Present(buffer)
	End Method

	Private
	Method ResetAndConfigure:Int()
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(200)
		If Not GPIOPut(resetPin, False) Then Return False
		SleepMicroseconds(2000)
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(200)
		' The V1 sequence configures the controller before the first BUSY wait.
		For Local entry:TDisplayInitCommand = EachIn initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local parameters:Byte Ptr
			If entry.parameters.length Then parameters = Varptr entry.parameters[0]
			If Not Command(entry.command, parameters, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Return True
	End Method

	Method WriteImage:Int(pixels:Byte Ptr, stride:Int)
		If Not Command($10) Then Return False
		GPIOPut(dataCommandPin, True)
		GPIOPut(chipSelectPin, False)
		Local count:Int
		For Local y:Int = 0 Until displayHeight
			Local source:Byte Ptr = pixels + Size_T(y) * stride
			For Local x:Int = 0 Until displayWidth Step 4
				transfer[count] = Byte((PaletteIndex(source) Shl 6) | (PaletteIndex(source + 2) Shl 4) | ..
					(PaletteIndex(source + 4) Shl 2) | PaletteIndex(source + 6))
				source :+ 8
				count :+ 1
				If count = transfer.length Then
					If SPIWriteBlocking(controller, Varptr transfer[0], count) <> count Then
						GPIOPut(chipSelectPin, True)
						Return False
					End If
					count = 0
				End If
			Next
		Next
		Local ok:Int = True
		If count Then ok = SPIWriteBlocking(controller, Varptr transfer[0], count) = count
		GPIOPut(chipSelectPin, True)
		Return ok
	End Method

	Method Command:Int(opcode:Byte, parameters:Byte Ptr = Null, count:Int = 0)
		GPIOPut(dataCommandPin, False)
		GPIOPut(chipSelectPin, False)
		Local ok:Int = SPIWriteBlocking(controller, Varptr opcode, 1) = 1
		GPIOPut(chipSelectPin, True)
		If Not ok Or Not count Then Return ok

		' Match the reference's separate CS pulses for register parameters.
		GPIOPut(dataCommandPin, True)
		For Local i:Int = 0 Until count
			GPIOPut(chipSelectPin, False)
			ok = SPIWriteBlocking(controller, parameters + i, 1) = 1
			GPIOPut(chipSelectPin, True)
			If Not ok Then Return False
		Next
		Return True
	End Method

	Method CommandByte:Int(opcode:Byte, parameter:Byte)
		Return Command(opcode, Varptr parameter, 1)
	End Method

	Method PowerDown:Int()
		If Not CommandByte($02, $00) Or Not WaitIdle(5000) Then Return False
		Return CommandByte($07, $a5)
	End Method

	Method WaitIdle:Int(timeout:UInt, requireBusy:Int = False)
		Local started:ULong = MonotonicMilliseconds()
		If requireBusy Then
			While GPIOGet(busyPin)
				If MonotonicMilliseconds() - started >= 1000 Then Return False
				SleepMilliseconds(5)
			Wend
		Else
			SleepMilliseconds(100)
		End If
		While Not GPIOGet(busyPin)
			If MonotonicMilliseconds() - started >= timeout Then Return False
			SleepMilliseconds(10)
		Wend
		Return True
	End Method

	Method Fail:Int(message:String)
		errorMessage = message
		Return DisplayErrorGeneric
	End Method
End Type

Private
Function PaletteIndex:Byte(source:Byte Ptr)
	Local rgb:Int = Int(source[0]) | (Int(source[1]) Shl 8)
	Local r:Int = ((rgb Shr 11) & 31) * 255 / 31
	Local g:Int = ((rgb Shr 5) & 63) * 255 / 63
	Local b:Int = (rgb & 31) * 255 / 31
	' Maximize the decrease in squared distance relative to black.
	Local redScore:Int = 2 * r - 255
	Local yellowScore:Int = redScore + 2 * g - 255
	Local whiteScore:Int = yellowScore + 2 * b - 255
	If whiteScore > 0 And whiteScore >= redScore And whiteScore >= yellowScore Then Return 1
	If yellowScore > 0 And yellowScore >= redScore Then Return 2
	If redScore > 0 Then Return 3
	Return 0
End Function
?
