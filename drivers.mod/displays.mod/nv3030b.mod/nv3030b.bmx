' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: NV3030B colour LCDs using portable SPI.
about: A panel configuration supplies the geometry, scan direction, inversion
and initialization commands. The caller configures the SPI controller first.
End Rem
Module Embedded.Drivers.Displays.NV3030B
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel-specific NV3030B configuration.
End Rem
Type TNV3030BConfig Extends TDisplayPanelConfig
	Rem
	bbdoc: Controller memory access register, including RGB/BGR order and scan direction. Keep the column and row axes unswapped; use orientation for logical rotation.
	End Rem
	Field memoryAccess:Byte = $00

	Rem
	bbdoc: Creates the Waveshare 1.5-inch 240x280 rounded IPS panel configuration.
	returns: A configurable panel description.
	End Rem
	Function Waveshare240x280:TNV3030BConfig()
		Local config:TNV3030BConfig = New TNV3030BConfig
		config.width = 240
		config.height = 280
		config.rowOffset = 20
		config.inverted = True
		config.recommendedBusHz = 10000000
		config.initialization = WaveshareCommands()
		Return config
	End Function
End Type

Rem
bbdoc: A NV3030B-compatible SPI RGB565 display.
End Rem
Type TNV3030BDisplay Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field config:TNV3030BConfig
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
	Function Create:TNV3030BDisplay(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, resetPin:UInt, config:TNV3030BConfig)
		If controller < 0 Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				(config.memoryAccess & $20) Or config.width > 240 Or config.height > 320 Or config.columnOffset < 0 Or config.rowOffset < 0 Or ..
				config.columnOffset > 240 - config.width Or config.rowOffset > 320 - config.height Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null
		Local display:TNV3030BDisplay = New TNV3030BDisplay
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
		SleepMilliseconds(100)
		GPIOPut(resetPin, False)
		SleepMilliseconds(100)
		GPIOPut(resetPin, True)
		SleepMilliseconds(100)
		Local access:Byte = config.memoryAccess
		If Not Command($36, Varptr access, 1) Then Return False
		For Local entry:TDisplayInitCommand = EachIn config.initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local params:Byte Ptr
			If entry.parameters.length Then params = Varptr entry.parameters[0]
			If Not Command(entry.command, params, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Local pixelFormat:Byte = $55
		If Not Command($3a, Varptr pixelFormat, 1) Then Return False
		If config.inverted Then
			If Not Command($21) Then Return False
		Else
			If Not Command($20) Then Return False
		End If
		If Not Command($11) Then Return False
		SleepMilliseconds(120)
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
		Local x1:Int = Int(Min(Long(displayWidth), Long(x) + width))
		Local y1:Int = Int(Min(Long(displayHeight), Long(y) + height))
		If x1 <= x0 Or y1 <= y0 Then Return DisplayErrorInvalidArgument
		If Not Window($2a, columnOffset + x0, columnOffset + x1 - 1) Or ..
				Not Window($2b, rowOffset + y0, rowOffset + y1 - 1) Then Return DisplayErrorGeneric
		GPIOPut(chipSelectPin, False)
		GPIOPut(dataCommandPin, False)
		Local writeCommand:Byte = $2c
		If SPIWriteBlocking(controller, Varptr writeCommand, 1) <> 1 Then
			GPIOPut(chipSelectPin, True)
			Return DisplayErrorGeneric
		End If
		GPIOPut(dataCommandPin, True)
		Local count:Int
		For Local py:Int = y0 Until y1
			Local source:Byte Ptr = pixels + py * stride + x0 * 2
			For Local px:Int = x0 Until x1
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

	Private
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
' Register values for the Waveshare module from the Raspberry Pi reference.
' https://files.waveshare.com/upload/d/de/LCD_1.5_Code.zip
Function WaveshareCommands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($FD, [Byte($06), Byte($08)]), ..
		TDisplayInitCommand.Create($61, [Byte($07), Byte($04)]), ..
		TDisplayInitCommand.Create($62, [Byte($00), Byte($44), Byte($45)]), ..
		TDisplayInitCommand.Create($63, [Byte($41), Byte($07), Byte($12), Byte($12)]), ..
		TDisplayInitCommand.Create($64, [Byte($37)]), ..
		TDisplayInitCommand.Create($65, [Byte($09), Byte($10), Byte($21)]), ..
		TDisplayInitCommand.Create($66, [Byte($09), Byte($10), Byte($21)]), ..
		TDisplayInitCommand.Create($67, [Byte($21), Byte($40)]), ..
		TDisplayInitCommand.Create($68, [Byte($90), Byte($4C), Byte($50), Byte($70)]), ..
		TDisplayInitCommand.Create($B1, [Byte($0F), Byte($02), Byte($01)]), ..
		TDisplayInitCommand.Create($B4, [Byte($01)]), ..
		TDisplayInitCommand.Create($B5, [Byte($02), Byte($02), Byte($0A), Byte($14)]), ..
		TDisplayInitCommand.Create($B6, [Byte($04), Byte($01), Byte($9F), Byte($00), Byte($02)]), ..
		TDisplayInitCommand.Create($DF, [Byte($11)]), ..
		TDisplayInitCommand.Create($E2, [Byte($03), Byte($00), Byte($00), Byte($30), Byte($33), Byte($3F)]), ..
		TDisplayInitCommand.Create($E5, [Byte($3F), Byte($33), Byte($30), Byte($00), Byte($00), Byte($03)]), ..
		TDisplayInitCommand.Create($E1, [Byte($05), Byte($67)]), ..
		TDisplayInitCommand.Create($E4, [Byte($67), Byte($06)]), ..
		TDisplayInitCommand.Create($E0, [Byte($05), Byte($06), Byte($0A), Byte($0C), Byte($0B), Byte($0B), Byte($13), Byte($19)]), ..
		TDisplayInitCommand.Create($E3, [Byte($18), Byte($13), Byte($0D), Byte($09), Byte($0B), Byte($0B), Byte($05), Byte($06)]), ..
		TDisplayInitCommand.Create($E6, [Byte($00), Byte($FF)]), ..
		TDisplayInitCommand.Create($E7, [Byte($01), Byte($04), Byte($03), Byte($03), Byte($00), Byte($12)]), ..
		TDisplayInitCommand.Create($E8, [Byte($00), Byte($70), Byte($00)]), ..
		TDisplayInitCommand.Create($EC, [Byte($52)]), ..
		TDisplayInitCommand.Create($F1, [Byte($01), Byte($01), Byte($02)]), ..
		TDisplayInitCommand.Create($F6, [Byte($01), Byte($30), Byte($00), Byte($00)]), ..
		TDisplayInitCommand.Create($FD, [Byte($FA), Byte($FC)])]
End Function
?
