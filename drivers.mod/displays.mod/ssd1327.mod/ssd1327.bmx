' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib

SuperStrict

Rem
bbdoc: SSD1327 four-bit greyscale OLEDs over portable four-wire SPI.
about: The driver quantizes RGB888 pixels during synchronous presentation.
The application configures and initializes the SPI controller first.
End Rem
Module Embedded.Drivers.Displays.SSD1327
?embedded

ModuleInfo "Version: 0.1"
ModuleInfo "License: zlib/libpng"

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel settings for an SSD1327 OLED.
End Rem
Type TSSD1327Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Controller remap register. Use horizontal address increment.
	End Rem
	Field remap:Byte = $51

	Rem
	bbdoc: Creates settings for the Waveshare 1.32-inch 128x96 OLED in SPI mode.
	End Rem
	Function Waveshare128x96:TSSD1327Config()
		Local config:TSSD1327Config = New TSSD1327Config
		config.width = 128
		config.height = 96
		config.recommendedBusHz = 4000000
		' Register values from OLED_1in32.c in the Waveshare reference archive.
		' https://files.waveshare.com/upload/2/2c/OLED_Module_Code.7z
		config.initialization = [..
			TDisplayInitCommand.Create($81, [Byte($80)]), ..
			TDisplayInitCommand.Create($a1, [Byte($00)]), ..
			TDisplayInitCommand.Create($a2, [Byte($00)]), ..
			TDisplayInitCommand.Create($a8, [Byte($7f)]), ..
			TDisplayInitCommand.Create($b1, [Byte($f1)]), ..
			TDisplayInitCommand.Create($b3, [Byte($00)]), ..
			TDisplayInitCommand.Create($ab, [Byte($01)]), ..
			TDisplayInitCommand.Create($b6, [Byte($0f)]), ..
			TDisplayInitCommand.Create($be, [Byte($0f)]), ..
			TDisplayInitCommand.Create($bc, [Byte($08)]), ..
			TDisplayInitCommand.Create($d5, [Byte($62)], 200)]
		Return config
	End Function
End Type

Rem
bbdoc: An SPI SSD1327 greyscale display.
End Rem
Type TSSD1327Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field displayWidth:Int
	Field displayHeight:Int
	Field columnOffset:Int
	Field rowOffset:Int
	Field config:TSSD1327Config
	Field initialized:Int
	Field commandBuffer:Byte[]
	Field dataBuffer:Byte[]

	Public
	Rem
	bbdoc: Creates a display description using an initialized SPI controller.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Panel configuration. Width and column offset must be even.
	returns: A display description or Null for invalid settings.
	End Rem
	Function Create:TSSD1327Display(controller:Int, chipSelectPin:UInt, ..
			dataCommandPin:UInt, resetPin:UInt, config:TSSD1327Config)
		If controller < 0 Or Not config Then Return Null
		If config.width <= 0 Or config.width > 128 Or (config.width & 1) Or ..
				config.height <= 0 Or config.height > 128 Or ..
				config.columnOffset < 0 Or config.columnOffset > 128 - config.width Or (config.columnOffset & 1) Or ..
				config.rowOffset < 0 Or config.rowOffset > 128 - config.height Or (config.remap & $04) Then Return Null
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null

		Local display:TSSD1327Display = New TSSD1327Display
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.dataCommandPin = dataCommandPin
		display.resetPin = resetPin
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.columnOffset = config.columnOffset
		display.rowOffset = config.rowOffset
		display.config = config
		display.commandBuffer = New Byte[6]
		display.dataBuffer = New Byte[512]
		If Not display.SetOrientation(config.orientation) Then Return Null
		Return display
	End Function

	Rem
	bbdoc: Returns the configured visible panel width.
	returns: The native width in pixels.
	End Rem
	Method Width:Int() Override
		Return displayWidth
	End Method

	Rem
	bbdoc: Returns the configured visible panel height.
	returns: The native height in pixels.
	End Rem
	Method Height:Int() Override
		Return displayHeight
	End Method

	Rem
	bbdoc: Returns the raster format accepted by this driver.
	returns: DisplayPixelFormatRGB888.
	End Rem
	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatRGB888
	End Method

	Rem
	bbdoc: Resets the controller, clears display RAM, and enables output.
	returns: True when GPIO, SPI format, and every controller transfer succeed.
	End Rem
	Method Initialize:Int()
		initialized = False
		If Not GPIOInit(chipSelectPin) Or Not GPIOSetOutput(chipSelectPin) Or ..
				Not GPIOInit(dataCommandPin) Or Not GPIOSetOutput(dataCommandPin) Or ..
				Not GPIOInit(resetPin) Or Not GPIOSetOutput(resetPin) Then Return False
		If Not GPIOPut(chipSelectPin, True) Or Not GPIOPut(resetPin, True) Then Return False
		If Not SPISetFormat(controller, 8, SPIClockPolarity0, SPIClockPhase0, ..
				SPIBitOrderMSBFirst) Then Return False

		SleepMilliseconds(100)
		If Not GPIOPut(resetPin, False) Then Return False
		SleepMilliseconds(100)
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(100)

		If Not SendCommands([Byte($fd), Byte($12), Byte($ae), Byte($a0), config.remap]) Then Return False
		For Local entry:TDisplayInitCommand = EachIn config.initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local bytes:Byte[] = New Byte[entry.parameters.length + 1]
			bytes[0] = entry.command
			For Local i:Int = 0 Until entry.parameters.length
				bytes[i + 1] = entry.parameters[i]
			Next
			If Not SendCommands(bytes) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		If config.inverted Then
			If Not SendCommand($a7) Then Return False
		Else
			If Not SendCommand($a4) Then Return False
		End If

		For Local i:Int = 0 Until dataBuffer.length
			dataBuffer[i] = 0
		Next
		If Not BeginWindow(0, 0, 128, 128) Then Return False
		For Local remaining:Int = 8192 To 1 Step -512
			If Not WriteBufferedData(512) Then Return False
		Next
		GPIOPut(chipSelectPin, True)
		initialized = SendCommand($af)
		Return initialized
	End Method

	Rem
	bbdoc: Enables or disables panel output while preserving display RAM.
	param: True to turn the display on, or False to turn it off.
	returns: True when the initialized controller accepts the command.
	End Rem
	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
		If enabled Then Return SendCommand($af)
		Return SendCommand($ae)
	End Method

	Rem
	bbdoc: Sends a clipped RGB888 region as packed four-bit greyscale.
	param: Pointer to the complete row-major RGB888 raster.
	param: Bytes between raster rows.
	param: Pixel format, which must be DisplayPixelFormatRGB888.
	param: Requested left edge.
	param: Requested top edge.
	param: Requested width.
	param: Requested height.
	returns: True on success, or a DisplayError value.
	about: Each controller RAM column holds two horizontal pixels. Odd
	edges expand to include the neighbour from the same framebuffer.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatRGB888 Then Return DisplayErrorUnsupportedFormat
		If stride < displayWidth * 3 Or width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument

		Local x0:Int = Max(0, x)
		Local y0:Int = Max(0, y)
		Local x1:Int = Int(Min(Long(displayWidth), Long(x) + width))
		Local y1:Int = Int(Min(Long(displayHeight), Long(y) + height))
		If x0 >= x1 Or y0 >= y1 Then Return DisplayErrorInvalidArgument
		x0 = x0 & $fffffffe
		x1 = (x1 + 1) & $fffffffe

		If Not BeginWindow(columnOffset + x0, rowOffset + y0, ..
				columnOffset + x1, rowOffset + y1) Then Return DisplayErrorGeneric

		Local count:Int
		For Local row:Int = y0 Until y1
			Local source:Byte Ptr = pixels + Size_T(row) * stride + x0 * 3
			For Local column:Int = x0 Until x1 Step 2
				dataBuffer[count] = Byte((GreyLevel(source) Shl 4) | GreyLevel(source + 3))
				source :+ 6
				count :+ 1
				If count = dataBuffer.length Then
					If Not WriteBufferedData(count) Then Return DisplayErrorGeneric
					count = 0
				End If
			Next
		Next
		If count And Not WriteBufferedData(count) Then Return DisplayErrorGeneric
		GPIOPut(chipSelectPin, True)
		Return True
	End Method

	Private
	Method SendCommand:Int(command:Byte)
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		Local written:Int = SPIWriteBlocking(controller, Varptr command, 1)
		GPIOPut(chipSelectPin, True)
		Return written = 1
	End Method

	Method SendCommands:Int(commands:Byte[])
		If Not commands Or commands.length = 0 Then Return False
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		Local written:Int = SPIWriteBlocking(controller, Varptr commands[0], commands.length)
		GPIOPut(chipSelectPin, True)
		Return written = commands.length
	End Method

	' Convert exclusive pixel bounds to inclusive controller addresses.
	Method BeginWindow:Int(left:Int, top:Int, right:Int, bottom:Int)
		commandBuffer[0] = $15
		commandBuffer[1] = Byte(left Shr 1)
		commandBuffer[2] = Byte((right - 1) Shr 1)
		commandBuffer[3] = $75
		commandBuffer[4] = Byte(top)
		commandBuffer[5] = Byte(bottom - 1)
		If Not SendCommands(commandBuffer) Then Return False
		GPIOPut(dataCommandPin, True)
		GPIOPut(chipSelectPin, False)
		Return True
	End Method

	Method WriteBufferedData:Int(length:Int)
		If SPIWriteBlocking(controller, Varptr dataBuffer[0], length) = length Then Return True
		GPIOPut(chipSelectPin, True)
		Return False
	End Method
End Type

Private
Function GreyLevel:Int(rgb:Byte Ptr)
	' BT.601 luma weights scaled to sum to 256, rounded to the nearest nibble.
	Local luma:Int = (77 * Int(rgb[0]) + 150 * Int(rgb[1]) + 29 * Int(rgb[2]) + 128) Shr 8
	Return (luma + 8) / 17
End Function
?
