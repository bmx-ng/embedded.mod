' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: GC9D01 colour LCDs using portable SPI.
about: A panel configuration supplies the geometry, scan direction, inversion
and initialization commands. The caller configures the SPI controller first.
End Rem
Module Embedded.Drivers.Displays.GC9D01
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel-specific GC9D01 configuration.
End Rem
Type TGC9D01Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Controller memory access register, including component order and scan direction.
	about: Keep the column and row axes unswapped. Use orientation for logical rotation.
	End Rem
	Field memoryAccess:Byte = $00

	Rem
	bbdoc: Creates the Waveshare 0.71-inch 160x160 round IPS panel configuration.
	returns: A configurable panel description.
	End Rem
	Function Waveshare160x160:TGC9D01Config()
		Local config:TGC9D01Config = New TGC9D01Config
		config.width = 160
		config.height = 160
		config.recommendedBusHz = 10000000
		config.initialization = WaveshareCommands()
		Return config
	End Function
End Type

Rem
bbdoc: A GC9D01-compatible SPI RGB565 display.
End Rem
Type TGC9D01Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field config:TGC9D01Config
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
	Function Create:TGC9D01Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, resetPin:UInt, config:TGC9D01Config)
		If controller < 0 Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				(config.memoryAccess & $20) Or config.width > 160 Or config.height > 160 Or config.columnOffset < 0 Or config.rowOffset < 0 Or ..
				config.columnOffset > 160 - config.width Or config.rowOffset > 160 - config.height Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null
		Local display:TGC9D01Display = New TGC9D01Display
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
		If Not Command($11) Then Return False
		SleepMilliseconds(200)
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
' Panel register values from the Waveshare TFT_eSPI example (GC9D01_Init.h).
' https://files.waveshare.com/wiki/0.71inch-LCD-Module/0.71inch-LCD-Module-Demo.zip
Function WaveshareCommands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($FE), ..
		TDisplayInitCommand.Create($EF), ..
		TDisplayInitCommand.Create($80, [Byte($FF)]), ..
		TDisplayInitCommand.Create($81, [Byte($FF)]), ..
		TDisplayInitCommand.Create($82, [Byte($FF)]), ..
		TDisplayInitCommand.Create($83, [Byte($FF)]), ..
		TDisplayInitCommand.Create($84, [Byte($FF)]), ..
		TDisplayInitCommand.Create($85, [Byte($FF)]), ..
		TDisplayInitCommand.Create($86, [Byte($FF)]), ..
		TDisplayInitCommand.Create($87, [Byte($FF)]), ..
		TDisplayInitCommand.Create($88, [Byte($FF)]), ..
		TDisplayInitCommand.Create($89, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8A, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8B, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8C, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8D, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8E, [Byte($FF)]), ..
		TDisplayInitCommand.Create($8F, [Byte($FF)]), ..
		TDisplayInitCommand.Create($EC, [Byte($01)]), ..
		TDisplayInitCommand.Create($74, [Byte($02), Byte($0E), Byte($00), Byte($00), Byte($00), Byte($00), Byte($00)]), ..
		TDisplayInitCommand.Create($98, [Byte($3E)]), ..
		TDisplayInitCommand.Create($99, [Byte($3E)]), ..
		TDisplayInitCommand.Create($B5, [Byte($0D), Byte($0D)]), ..
		TDisplayInitCommand.Create($60, [Byte($38), Byte($0F), Byte($79), Byte($67)]), ..
		TDisplayInitCommand.Create($61, [Byte($38), Byte($11), Byte($79), Byte($67)]), ..
		TDisplayInitCommand.Create($64, [Byte($38), Byte($17), Byte($71), Byte($5F), Byte($79), Byte($67)]), ..
		TDisplayInitCommand.Create($65, [Byte($38), Byte($13), Byte($71), Byte($5B), Byte($79), Byte($67)]), ..
		TDisplayInitCommand.Create($6A, [Byte($00), Byte($00)]), ..
		TDisplayInitCommand.Create($6C, [Byte($22), Byte($02), Byte($22), Byte($02), Byte($22), Byte($22), Byte($50)]), ..
		TDisplayInitCommand.Create($6E, [Byte($03), Byte($03), Byte($01), Byte($01), Byte($00), Byte($00), Byte($0F), Byte($0F), Byte($0D), Byte($0D), Byte($0B), Byte($0B), Byte($09), Byte($09), Byte($00), Byte($00), Byte($00), Byte($00), Byte($0A), Byte($0A), Byte($0C), Byte($0C), Byte($0E), Byte($0E), Byte($10), Byte($10), Byte($00), Byte($00), Byte($02), Byte($02), Byte($04), Byte($04)]), ..
		TDisplayInitCommand.Create($BF, [Byte($01)]), ..
		TDisplayInitCommand.Create($F9, [Byte($40)]), ..
		TDisplayInitCommand.Create($9B, [Byte($3B)]), ..
		TDisplayInitCommand.Create($93, [Byte($33), Byte($7F), Byte($00)]), ..
		TDisplayInitCommand.Create($7E, [Byte($30)]), ..
		TDisplayInitCommand.Create($70, [Byte($0D), Byte($02), Byte($08), Byte($0D), Byte($02), Byte($08)]), ..
		TDisplayInitCommand.Create($71, [Byte($0D), Byte($02), Byte($08)]), ..
		TDisplayInitCommand.Create($91, [Byte($0E), Byte($09)]), ..
		TDisplayInitCommand.Create($C3, [Byte($19)]), ..
		TDisplayInitCommand.Create($C4, [Byte($19)]), ..
		TDisplayInitCommand.Create($C9, [Byte($3C)]), ..
		TDisplayInitCommand.Create($F0, [Byte($53), Byte($15), Byte($0A), Byte($04), Byte($00), Byte($3E)]), ..
		TDisplayInitCommand.Create($F2, [Byte($53), Byte($15), Byte($0A), Byte($04), Byte($00), Byte($3A)]), ..
		TDisplayInitCommand.Create($F1, [Byte($56), Byte($A8), Byte($7F), Byte($33), Byte($34), Byte($5F)]), ..
		TDisplayInitCommand.Create($F3, [Byte($52), Byte($A4), Byte($7F), Byte($33), Byte($34), Byte($DF)])]
End Function
?
