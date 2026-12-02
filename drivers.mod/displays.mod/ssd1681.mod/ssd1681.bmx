' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: SSD1681 three-colour e-paper over portable SPI.
about: Presentation converts RGB565 to black, white or red and
performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.SSD1681
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Type TSSD1681Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Maximum wait for BUSY to clear during a full refresh, in milliseconds.
	End Rem
	Field refreshTimeoutMs:UInt = 60000

	Rem
	bbdoc: Waveshare 1.54-inch e-Paper Module (B), V2, 200x200.
	End Rem
	Function Waveshare154BV2:TSSD1681Config()
		Local config:TSSD1681Config = New TSSD1681Config
		config.width = 200
		config.height = 200
		config.recommendedBusHz = 2000000
		' Panel settings from the Waveshare EPD_1in54b_V2 reference.
		config.initialization = [..
			TDisplayInitCommand.Create($3c, [Byte($05)]), ..
			TDisplayInitCommand.Create($18, [Byte($80)])]
		Return config
	End Function
End Type

Type TSSD1681Display Extends TDisplay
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
	param: Active-high BUSY input GPIO.
	param: Panel configuration. Width must be a multiple of eight pixels.
	returns: The display or Null for invalid settings.
	End Rem
	Function Create:TSSD1681Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TSSD1681Config)
		If controller < 0 Or controller >= SPIControllerCount() Or Not config Then Return Null
		If config.width <= 0 Or (config.width & 7) Or config.height <= 0 Or ..
				config.width > 200 Or config.height > 200 Or Not config.refreshTimeoutMs Then Return Null
		If config.columnOffset Or config.rowOffset Or config.inverted Then Return Null
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Or Not GPIOIsValid(busyPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or chipSelectPin = busyPin Or ..
				dataCommandPin = resetPin Or dataCommandPin = busyPin Or resetPin = busyPin Then Return Null
		Local display:TSSD1681Display = New TSSD1681Display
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
		If Not WritePlane($24, pixels, stride, False) Then Return Fail("black plane transfer failed")
		If Not WritePlane($26, pixels, stride, True) Then Return Fail("red plane transfer failed")
		If Not CommandByte($22, $f7) Or Not Command($20) Then Return Fail("refresh command failed")
		If Not WaitIdle(refreshTimeoutMs, True) Then Return Fail("refresh BUSY signal missing or timed out")
		If Not CommandByte($10, $01) Then Return Fail("panel refreshed but could not enter sleep")
		SleepMilliseconds(100)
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
		SleepMilliseconds(100)
		If Not GPIOPut(resetPin, False) Then Return False
		SleepMicroseconds(2000)
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(100)
		If Not WaitIdle(5000) Or Not Command($12) Or Not WaitIdle(5000) Then Return False

		Local lastRow:Int = displayHeight - 1
		Local gate:Byte[3]
		gate[0] = Byte(lastRow)
		gate[1] = Byte(lastRow Shr 8)
		gate[2] = $01
		If Not Command($01, Varptr gate[0], 3) Or Not CommandByte($11, $01) Then Return False

		Local columns:Byte[2]
		columns[1] = Byte(displayWidth / 8 - 1)
		If Not Command($44, Varptr columns[0], 2) Then Return False
		Local rows:Byte[4]
		rows[0] = Byte(lastRow)
		rows[1] = Byte(lastRow Shr 8)
		If Not Command($45, Varptr rows[0], 4) Then Return False
		For Local entry:TDisplayInitCommand = EachIn initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local parameters:Byte Ptr
			If entry.parameters.length Then parameters = Varptr entry.parameters[0]
			If Not Command(entry.command, parameters, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Return True
	End Method

	Method WritePlane:Int(opcode:Byte, pixels:Byte Ptr, stride:Int, redPlane:Int)
		Local rowCounter:Byte[2]
		rowCounter[0] = Byte(displayHeight - 1)
		rowCounter[1] = Byte((displayHeight - 1) Shr 8)
		If Not CommandByte($4e, 0) Or Not Command($4f, Varptr rowCounter[0], 2) Or Not Command(opcode) Then Return False
		GPIOPut(dataCommandPin, True)
		GPIOPut(chipSelectPin, False)
		Local count:Int
		For Local y:Int = 0 Until displayHeight
			Local source:Byte Ptr = pixels + Size_T(y) * stride
			For Local x:Int = 0 Until displayWidth Step 8
				Local packed:Int
				For Local bit:Int = 0 Until 8
					Local color:Byte = PaletteIndex(source)
					If (redPlane And color = 2) Or (Not redPlane And color <> 0) Then packed :| $80 Shr bit
					source :+ 2
				Next
				transfer[count] = Byte(packed)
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
	Local whiteScore:Int = redScore + 2 * g - 255 + 2 * b - 255
	If whiteScore > 0 And whiteScore >= redScore Then Return 1
	If redScore > 0 Then Return 2
	Return 0
End Function
?
