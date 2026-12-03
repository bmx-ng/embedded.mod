' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: JD9853 colour LCDs using portable SPI.
about: A panel configuration supplies the geometry, scan direction, inversion
and initialization commands. The caller configures the SPI controller first.
End Rem
Module Embedded.Drivers.Displays.JD9853
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel-specific JD9853 configuration.
End Rem
Type TJD9853Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Controller memory access register, including RGB/BGR order and scan direction.
	End Rem
	Field memoryAccess:Byte = $00

	Rem
	bbdoc: Creates a 240x296 IPS panel configuration.
	returns: A configurable panel description.
	End Rem
	Function Panel240x296:TJD9853Config()
		Local config:TJD9853Config = New TJD9853Config
		config.width = 240
		config.height = 296
		config.rowOffset = 0
		config.inverted = False
		config.recommendedBusHz = 16000000
		config.initialization = PanelCommands()
		Return config
	End Function
End Type

Rem
bbdoc: A JD9853-compatible SPI RGB565 display.
End Rem
Type TJD9853Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field config:TJD9853Config
	Field displayWidth:Int
	Field displayHeight:Int
	Field columnOffset:Int
	Field rowOffset:Int
	Field initialized:Int
	Field transferBuffer:Byte[]

	Public
	Rem
	bbdoc: Creates a display description using an initialized SPI controller.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Panel configuration.
	returns: A display description or Null for invalid settings.
	End Rem
	Function Create:TJD9853Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, resetPin:UInt, config:TJD9853Config)
		If controller < 0 Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				config.width > 240 Or config.height > 320 Or config.columnOffset < 0 Or config.rowOffset < 0 Or ..
				config.columnOffset > 240 - config.width Or config.rowOffset > 320 - config.height Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null
		Local display:TJD9853Display = New TJD9853Display
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.dataCommandPin = dataCommandPin
		display.resetPin = resetPin
		display.config = config
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.columnOffset = config.columnOffset
		display.rowOffset = config.rowOffset
		display.transferBuffer = New Byte[4092]
		If Not display.SetOrientation(config.orientation) Then Return Null
		Return display
	End Function

	Rem
	bbdoc: Returns the native visible width.
	returns: Width in pixels.
	End Rem
	Method Width:Int() Override
		Return displayWidth
	End Method

	Rem
	bbdoc: Returns the native visible height.
	returns: Height in pixels.
	End Rem
	Method Height:Int() Override
		Return displayHeight
	End Method

	Rem
	bbdoc: Returns the preferred raster pixel format.
	returns: DisplayPixelFormatRGB565.
	End Rem
	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatRGB565
	End Method

	Rem
	bbdoc: Resets and initializes the panel.
	returns: True when configuration and all transfers succeed.
	End Rem
	Method Initialize:Int()
		initialized = False
		If Not GPIOInit(chipSelectPin) Or Not GPIOSetOutput(chipSelectPin) Or ..
				Not GPIOInit(dataCommandPin) Or Not GPIOSetOutput(dataCommandPin) Or ..
				Not GPIOInit(resetPin) Or Not GPIOSetOutput(resetPin) Then Return False
		GPIOPut(chipSelectPin, True)
		GPIOPut(dataCommandPin, True)
		GPIOPut(resetPin, True)
		If Not SPISetFormat(controller, 8, SPIClockPolarity0, SPIClockPhase0, SPIBitOrderMSBFirst) Then Return False
		SleepMilliseconds(10)
		GPIOPut(resetPin, False)
		SleepMilliseconds(20)
		GPIOPut(resetPin, True)
		SleepMilliseconds(120)
		For Local entry:TDisplayInitCommand = EachIn config.initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local params:Byte Ptr
			If entry.parameters.length Then params = Varptr entry.parameters[0]
			If Not Command(entry.command, params, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Local pixelFormat:Byte = $05
		If Not Command($3a, Varptr pixelFormat, 1) Then Return False
		Local access:Byte = config.memoryAccess
		If Not Command($36, Varptr access, 1) Then Return False
		If config.inverted Then
			If Not Command($21) Then Return False
		Else
			If Not Command($20) Then Return False
		End If
		initialized = Command($29)
		SleepMilliseconds(150)
		Return initialized
	End Method

	Rem
	bbdoc: Enables or disables the panel.
	param: True to enable output.
	returns: True on success.
	End Rem
	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
		If enabled Then Return Command($29)
		Return Command($28)
	End Method

	Rem
	bbdoc: Synchronously presents a clipped rectangle from a full RGB565 framebuffer.
	param: Pointer to the complete raster.
	param: Stride in bytes.
	param: Pixel format, which must be DisplayPixelFormatRGB565.
	param: Rectangle left edge.
	param: Rectangle top edge.
	param: Rectangle width.
	param: Rectangle height.
	returns: True on success or a DisplayError value.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or stride < displayWidth * 2 Or width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatRGB565 Then Return DisplayErrorUnsupportedFormat
		Local x0:Int = Max(0, x)
		Local y0:Int = Max(0, y)
		Local x1:Int = Min(displayWidth, x + width)
		Local y1:Int = Min(displayHeight, y + height)
		If x1 <= x0 Or y1 <= y0 Then Return DisplayErrorInvalidArgument
		Return TransferRegion(pixels, stride, x0, y0, x1 - x0, y1 - y0, x0, y0)
	End Method

	Method Capabilities:Int() Override
		Return DisplayCapabilityPartialPresent | DisplayCapabilityLocalPresent
	End Method

	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or x < 0 Or y < 0 Or width <= 0 Or height <= 0 Or ..
				width > displayWidth - x Or height > displayHeight - y Or stride < DisplayMinimumStride(width, format) Then ..
			Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatRGB565 Then Return DisplayErrorUnsupportedFormat
		Return TransferRegion(pixels, stride, x, y, width, height, 0, 0)
	End Method

	Private
	Method TransferRegion:Int(pixels:Byte Ptr, stride:Int, x:Int, y:Int, width:Int, height:Int, ..
			sourceX:Int, sourceY:Int)
		If Not Window($2a, columnOffset + x, columnOffset + x + width - 1) Or ..
				Not Window($2b, rowOffset + y, rowOffset + y + height - 1) Then Return DisplayErrorGeneric
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		Local writeCommand:Byte = $2c
		If SPIWriteBlocking(controller, Varptr writeCommand, 1) <> 1 Then
			GPIOPut(chipSelectPin, True)
			Return DisplayErrorGeneric
		End If
		GPIOPut(dataCommandPin, True)
		Local count:Int
		For Local row:Int = 0 Until height
			Local source:Byte Ptr = pixels + (sourceY + row) * stride + sourceX * 2
			For Local column:Int = 0 Until width
				transferBuffer[count] = source[1]
				transferBuffer[count + 1] = source[0]
				source :+ 2
				count :+ 2
				If count = transferBuffer.length Then
					If SPIWriteBlocking(controller, Varptr transferBuffer[0], count) <> count Then
						GPIOPut(chipSelectPin, True)
						Return DisplayErrorGeneric
					End If
					count = 0
				End If
			Next
		Next
		Local result:Int = True
		If count Then result = SPIWriteBlocking(controller, Varptr transferBuffer[0], count) = count
		GPIOPut(chipSelectPin, True)
		If Not result Then Return DisplayErrorGeneric
		Return True
	End Method

	Method Command:Int(command:Byte, params:Byte Ptr = Null, count:Int = 0)
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		Local result:Int = SPIWriteBlocking(controller, Varptr command, 1) = 1
		If result And count Then
			GPIOPut(dataCommandPin, True)
			result = SPIWriteBlocking(controller, params, count) = count
		End If
		GPIOPut(chipSelectPin, True)
		Return result
	End Method

	Method Window:Int(command:Byte, first:Int, last:Int)
		Local params:Byte[4]
		params[0] = Byte(first Shr 8)
		params[1] = Byte(first)
		params[2] = Byte(last Shr 8)
		params[3] = Byte(last)
		Return Command(command, Varptr params[0], 4)
	End Method
End Type

Private
' Panel initialization adapted from the published BOE 240x284 register data.
' Verified with the 240x296 panel using the zero RAM offset.
' Source: https://github.com/mydazy/esp_lcd_jd9853/blob/main/esp_lcd_jd9853.c
' See UPSTREAM_LICENSE.txt (Apache-2.0).
Function PanelCommands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($DF, [Byte($98), Byte($53)], 0), ..
		TDisplayInitCommand.Create($DE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B2, [Byte($25)], 0), ..
		TDisplayInitCommand.Create($B7, [Byte($00), Byte($21), Byte($00), Byte($49)], 0), ..
		TDisplayInitCommand.Create($BB, [Byte($1F), Byte($9A), Byte($55), Byte($73), Byte($63), Byte($F0)], 0), ..
		TDisplayInitCommand.Create($C0, [Byte($22), Byte($22)], 0), ..
		TDisplayInitCommand.Create($C1, [Byte($12)], 0), ..
		TDisplayInitCommand.Create($C3, [Byte($7D), Byte($07), Byte($14), Byte($06), Byte($C8), Byte($6A), Byte($6C), Byte($77)], 0), ..
		TDisplayInitCommand.Create($C4, [Byte($00), Byte($00), Byte($A0), Byte($6F), Byte($1E), Byte($1A), Byte($16), Byte($79), Byte($1E), Byte($1A), Byte($16), Byte($82)], 0), ..
		TDisplayInitCommand.Create($C8, [Byte($3F), Byte($2C), Byte($26), Byte($20), Byte($25), Byte($26), Byte($21), Byte($21), Byte($1F), Byte($1F), Byte($1F), Byte($13), Byte($11), Byte($0B), Byte($04), Byte($00), Byte($3F), Byte($2C), Byte($26), Byte($20), Byte($25), Byte($27), Byte($21), Byte($21), Byte($1F), Byte($1F), Byte($1F), Byte($13), Byte($11), Byte($0B), Byte($04), Byte($00)], 0), ..
		TDisplayInitCommand.Create($D0, [Byte($04), Byte($06), Byte($62), Byte($0F), Byte($00)], 0), ..
		TDisplayInitCommand.Create($D7, [Byte($00), Byte($30)], 0), ..
		TDisplayInitCommand.Create($E6, [Byte($14)], 0), ..
		TDisplayInitCommand.Create($DE, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($B7, [Byte($03), Byte($13), Byte($EF), Byte($35), Byte($35)], 0), ..
		TDisplayInitCommand.Create($C1, [Byte($14), Byte($15), Byte($C0)], 0), ..
		TDisplayInitCommand.Create($C2, [Byte($06), Byte($3A), Byte($C7)], 0), ..
		TDisplayInitCommand.Create($C4, [Byte($72), Byte($12)], 0), ..
		TDisplayInitCommand.Create($BE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($DE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($35, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($11, Null, 120)]
End Function
?
