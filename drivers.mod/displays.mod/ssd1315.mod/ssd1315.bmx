' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib

SuperStrict

Rem
bbdoc: SSD1315-compatible monochrome OLED displays over portable four-wire SPI.
about: The driver accepts the shared row-major Mono1 display format and
converts it to the SSD1315's vertical eight-pixel page layout during synchronous
presentation. The application must configure and initialize the SPI controller
before calling Initialize.
End Rem
Module Embedded.Drivers.Displays.SSD1315
?embedded

ModuleInfo "Version: 0.1"
ModuleInfo "License: zlib/libpng"

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel settings for an SSD1315 OLED.
End Rem
Type TSSD1315Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Creates settings for the Waveshare 0.96-inch 128x64 OLED in SPI mode.
	End Rem
	Function Waveshare128x64:TSSD1315Config()
		Local config:TSSD1315Config = New TSSD1315Config
		config.width = 128
		config.height = 64
		config.recommendedBusHz = 4000000
		' Register values from OLED_0in96.c in the Waveshare reference archive.
		' https://files.waveshare.com/upload/2/2c/OLED_Module_Code.7z
		config.initialization = [..
			TDisplayInitCommand.Create($d5, [Byte($80)]), ..
			TDisplayInitCommand.Create($a8, [Byte($3f)]), ..
			TDisplayInitCommand.Create($d3, [Byte($00)]), ..
			TDisplayInitCommand.Create($40), ..
			TDisplayInitCommand.Create($8d, [Byte($14)]), ..
			TDisplayInitCommand.Create($a1), ..
			TDisplayInitCommand.Create($c8), ..
			TDisplayInitCommand.Create($da, [Byte($12)]), ..
			TDisplayInitCommand.Create($81, [Byte($cf)]), ..
			TDisplayInitCommand.Create($d9, [Byte($f1)]), ..
			TDisplayInitCommand.Create($db, [Byte($40)], 200)]
		Return config
	End Function
End Type

Rem
bbdoc: An SPI SSD1315-compatible monochrome display.
End Rem
Type TSSD1315Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field displayWidth:Int
	Field displayHeight:Int
	Field columnOffset:Int
	Field pageOffset:Int
	Field config:TSSD1315Config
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
	param: Panel configuration. Row offsets must be aligned to eight-pixel pages.
	returns: A display description or Null for invalid settings.
	End Rem
	Function Create:TSSD1315Display(controller:Int, chipSelectPin:UInt, ..
			dataCommandPin:UInt, resetPin:UInt, config:TSSD1315Config)
		If controller < 0 Or Not config Then Return Null
		If config.width <= 0 Or config.width > 128 Or config.height <= 0 Or config.height > 64 Or ..
				config.columnOffset < 0 Or config.columnOffset > 128 - config.width Or ..
				config.rowOffset < 0 Or config.rowOffset > 64 - config.height Or (config.rowOffset & 7) Then Return Null
		If Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null

		Local display:TSSD1315Display = New TSSD1315Display
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.dataCommandPin = dataCommandPin
		display.resetPin = resetPin
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.columnOffset = config.columnOffset
		display.pageOffset = config.rowOffset Shr 3
		display.config = config
		display.commandBuffer = New Byte[3]
		display.dataBuffer = New Byte[128]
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
	returns: DisplayPixelFormatMono1.
	End Rem
	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatMono1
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

		If Not SendCommand($ae) Then Return False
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
		' Select page addressing for the partial update path.
		If Not SendCommands([Byte($20), Byte($02), Byte($a4)]) Then Return False
		If config.inverted Then
			If Not SendCommand($a7) Then Return False
		Else
			If Not SendCommand($a6) Then Return False
		End If

		For Local i:Int = 0 Until dataBuffer.length
			dataBuffer[i] = 0
		Next
		For Local page:Int = 0 Until 8
			If Not WritePage(page, 0, 128) Then Return False
		Next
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
	bbdoc: Synchronously transfers a clipped Mono1 raster region over SPI.
	param: A pointer to the first byte of the complete row-major raster.
	param: The number of bytes between adjacent raster rows.
	param: The raster pixel format, which must be DisplayPixelFormatMono1.
	param: The requested physical left edge.
	param: The requested physical top edge.
	param: The requested region width in pixels.
	param: The requested region height in pixels.
	returns: True on success, or a DisplayError value on failure.
	about: The shared row-major, most-significant-bit-first Mono1 raster is
	converted during transfer to the SSD1315's vertical eight-pixel page layout.
	The requested rectangle is clipped to the panel and expanded to every
	controller page intersecting its vertical extent.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or pixels = Null Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		If stride < DisplayMinimumStride(displayWidth, format) Or width <= 0 Or ..
				height <= 0 Then Return DisplayErrorInvalidArgument

		Local x0:Int = Max(0, x)
		Local y0:Int = Max(0, y)
		Local x1:Int = Int(Min(Long(displayWidth), Long(x) + width))
		Local y1:Int = Int(Min(Long(displayHeight), Long(y) + height))
		If x0 >= x1 Or y0 >= y1 Then Return DisplayErrorInvalidArgument

		Local firstPage:Int = y0 Shr 3
		Local lastPage:Int = (y1 - 1) Shr 3
		For Local page:Int = firstPage To lastPage
			For Local px:Int = x0 Until x1
				Local packed:Byte
				For Local bit:Int = 0 Until 8
					Local py:Int = page * 8 + bit
					If py < displayHeight Then
						Local source:Byte = pixels[py * stride + (px Shr 3)]
						If source & ($80 Shr (px & 7)) Then packed :| Byte(1 Shl bit)
					End If
				Next
				dataBuffer[px - x0] = packed
			Next

			If Not WritePage(pageOffset + page, columnOffset + x0, x1 - x0) Then Return DisplayErrorGeneric
		Next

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

	Method WritePage:Int(page:Int, column:Int, length:Int)
		commandBuffer[0] = Byte($b0 | page)
		commandBuffer[1] = Byte($10 | (column Shr 4))
		commandBuffer[2] = Byte(column & $0f)
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		If SPIWriteBlocking(controller, Varptr commandBuffer[0], 3) <> 3 Then
			GPIOPut(chipSelectPin, True)
			Return False
		End If
		GPIOPut(dataCommandPin, True)
		Local written:Int = SPIWriteBlocking(controller, Varptr dataBuffer[0], length)
		GPIOPut(chipSelectPin, True)
		Return written = length
	End Method
End Type
?
