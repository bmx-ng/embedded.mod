' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: SSD1683 monochrome e-paper over portable SPI.
about: Presentation sends a packed Mono1 image and performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.SSD1683
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Type TSSD1683Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Maximum wait for BUSY to clear during a full refresh, in milliseconds.
	End Rem
	Field refreshTimeoutMs:UInt = 60000

	Rem
	bbdoc: WeAct Studio 4.2-inch E042A87, black and white, 400x300.
	End Rem
	Function WeAct42BW:TSSD1683Config()
		Local config:TSSD1683Config = New TSSD1683Config
		config.width = 400
		config.height = 300
		config.recommendedBusHz = 2000000
		' WeAct's solid-fill example counts down from row 299. Start at row 0
		' and increment both axes to keep top-down text upright.
		config.initialization = [..
			TDisplayInitCommand.Create($01, [Byte($2b), Byte($01), Byte($00)]), ..
			TDisplayInitCommand.Create($11, [Byte($03)]), ..
			TDisplayInitCommand.Create($44, [Byte(0), Byte(49)]), ..
			TDisplayInitCommand.Create($45, [Byte(0), Byte(0), Byte($2b), Byte($01)]), ..
			TDisplayInitCommand.Create($3c, [Byte($01)]), ..
			TDisplayInitCommand.Create($21, [Byte($40)]), ..
			TDisplayInitCommand.Create($4e, [Byte(0)]), ..
			TDisplayInitCommand.Create($4f, [Byte(0), Byte(0)])]
		Return config
	End Function
End Type

Type TSSD1683Display Extends TDisplay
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
	Function Create:TSSD1683Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TSSD1683Config)
		If controller < 0 Or controller >= SPIControllerCount() Or Not config Then Return Null
		If config.width <= 0 Or (config.width & 7) Or config.height <= 0 Or ..
				config.width > 400 Or config.height > 300 Or Not config.refreshTimeoutMs Then Return Null
		If Not config.initialization Or config.columnOffset Or config.rowOffset Or config.inverted Then Return Null
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Or Not GPIOIsValid(busyPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or chipSelectPin = busyPin Or ..
				dataCommandPin = resetPin Or dataCommandPin = busyPin Or resetPin = busyPin Then Return Null
		Local display:TSSD1683Display = New TSSD1683Display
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
		Return DisplayPixelFormatMono1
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
	bbdoc: Refreshes the entire panel from the supplied Mono1 raster.
	param: Pointer to the complete raster.
	param: Row stride in bytes.
	param: Pixel format, which must be DisplayPixelFormatMono1.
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
		If Not initialized Or Not enabled Or Not pixels Or stride < displayWidth / 8 Or ..
				width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		If Not ResetAndConfigure() Then Return Fail("reset or panel setup failed")
		If Not WriteImage(pixels, stride) Then Return Fail("monochrome transfer failed")
		If Not CommandByte($22, $f7) Or Not Command($20) Then Return Fail("refresh command failed")
		If Not WaitIdle(refreshTimeoutMs, True) Then Return Fail("refresh BUSY signal missing or timed out")
		If Not CommandByte($10, $01) Then Return Fail("panel refreshed but could not enter sleep")
		SleepMilliseconds(100)
		Return True
	End Method

	Rem
	bbdoc: Presents all dirty rectangles in a single full refresh.
	param: The complete Mono1 raster.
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
		Local rowBytes:Int = displayWidth / 8
		If Not BeginCommand($24) Then Return False
		' Mono1 already matches RAM: 1 is white, leftmost pixel in bit 7.
		Local ok:Int = True
		For Local y:Int = 0 Until displayHeight
			If SPIWriteBlocking(controller, pixels + Size_T(y) * stride, rowBytes) <> rowBytes Then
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
?
