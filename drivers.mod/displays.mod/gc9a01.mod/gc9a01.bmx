' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: GC9A01 and GC9A01A colour LCDs using portable SPI.
about: A panel configuration supplies the geometry, scan direction, inversion
and initialization commands. The caller configures the SPI controller first.
End Rem
Module Embedded.Drivers.Displays.GC9A01
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Panel-specific GC9A01 configuration.
End Rem
Type TGC9A01Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Controller memory access register, including RGB/BGR order and scan direction.
	End Rem
	Field memoryAccess:Byte = $48

	Rem
	bbdoc: Creates a common 240x240 round IPS panel configuration.
	returns: A configurable panel description.
	End Rem
	Function Round240x240:TGC9A01Config()
		Local config:TGC9A01Config = New TGC9A01Config
		config.width = 240
		config.height = 240
		config.inverted = True
		config.recommendedBusHz = 16000000
		config.initialization = RoundCommands()
		Return config
	End Function
End Type

Rem
bbdoc: A GC9A01-compatible SPI RGB565 display.
End Rem
Type TGC9A01Display Extends TDisplay
	Private
	Field controller:Int
	Field chipSelectPin:UInt
	Field dataCommandPin:UInt
	Field resetPin:UInt
	Field config:TGC9A01Config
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
	Function Create:TGC9A01Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, resetPin:UInt, config:TGC9A01Config)
		If controller < 0 Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				config.width > 240 Or config.height > 240 Or config.columnOffset < 0 Or config.rowOffset < 0 Or ..
				config.columnOffset > 240 - config.width Or config.rowOffset > 240 - config.height Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				Not GPIOIsValid(dataCommandPin) Or Not GPIOIsOutputCapable(dataCommandPin) Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If chipSelectPin = dataCommandPin Or chipSelectPin = resetPin Or dataCommandPin = resetPin Then Return Null
		Local display:TGC9A01Display = New TGC9A01Display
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
' Panel initialization register data adapted from Adafruit_GC9A01A.
' https://github.com/adafruit/Adafruit_GC9A01A/blob/main/Adafruit_GC9A01A.cpp
' See ADAFRUIT_NOTICE.txt for upstream attribution.
Function RoundCommands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($ef, Null, 0), ..
		TDisplayInitCommand.Create($eb, [Byte($14)], 0), ..
		TDisplayInitCommand.Create($fe, Null, 0), ..
		TDisplayInitCommand.Create($ef, Null, 0), ..
		TDisplayInitCommand.Create($eb, [Byte($14)], 0), ..
		TDisplayInitCommand.Create($84, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($85, [Byte($ff)], 0), ..
		TDisplayInitCommand.Create($86, [Byte($ff)], 0), ..
		TDisplayInitCommand.Create($87, [Byte($ff)], 0), ..
		TDisplayInitCommand.Create($88, [Byte($0a)], 0), ..
		TDisplayInitCommand.Create($89, [Byte($21)], 0), ..
		TDisplayInitCommand.Create($8a, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($8b, [Byte($80)], 0), ..
		TDisplayInitCommand.Create($8c, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($8d, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($8e, [Byte($ff)], 0), ..
		TDisplayInitCommand.Create($8f, [Byte($ff)], 0), ..
		TDisplayInitCommand.Create($b6, [Byte($00), Byte($00)], 0), ..
		TDisplayInitCommand.Create($90, [Byte($08), Byte($08), Byte($08), Byte($08)], 0), ..
		TDisplayInitCommand.Create($bd, [Byte($06)], 0), ..
		TDisplayInitCommand.Create($bc, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($ff, [Byte($60), Byte($01), Byte($04)], 0), ..
		TDisplayInitCommand.Create($c3, [Byte($13)], 0), ..
		TDisplayInitCommand.Create($c4, [Byte($13)], 0), ..
		TDisplayInitCommand.Create($c9, [Byte($22)], 0), ..
		TDisplayInitCommand.Create($be, [Byte($11)], 0), ..
		TDisplayInitCommand.Create($e1, [Byte($10), Byte($0e)], 0), ..
		TDisplayInitCommand.Create($df, [Byte($21), Byte($0c), Byte($02)], 0), ..
		TDisplayInitCommand.Create($f0, [Byte($45), Byte($09), Byte($08), Byte($08), Byte($26), Byte($2a)], 0), ..
		TDisplayInitCommand.Create($f1, [Byte($43), Byte($70), Byte($72), Byte($36), Byte($37), Byte($6f)], 0), ..
		TDisplayInitCommand.Create($f2, [Byte($45), Byte($09), Byte($08), Byte($08), Byte($26), Byte($2a)], 0), ..
		TDisplayInitCommand.Create($f3, [Byte($43), Byte($70), Byte($72), Byte($36), Byte($37), Byte($6f)], 0), ..
		TDisplayInitCommand.Create($ed, [Byte($1b), Byte($0b)], 0), ..
		TDisplayInitCommand.Create($ae, [Byte($77)], 0), ..
		TDisplayInitCommand.Create($cd, [Byte($63)], 0), ..
		TDisplayInitCommand.Create($e8, [Byte($34)], 0), ..
		TDisplayInitCommand.Create($62, [Byte($18), Byte($0d), Byte($71), Byte($ed), Byte($70), Byte($70), Byte($18), Byte($0f), Byte($71), Byte($ef), Byte($70), Byte($70)], 0), ..
		TDisplayInitCommand.Create($63, [Byte($18), Byte($11), Byte($71), Byte($f1), Byte($70), Byte($70), Byte($18), Byte($13), Byte($71), Byte($f3), Byte($70), Byte($70)], 0), ..
		TDisplayInitCommand.Create($64, [Byte($28), Byte($29), Byte($f1), Byte($01), Byte($f1), Byte($00), Byte($07)], 0), ..
		TDisplayInitCommand.Create($66, [Byte($3c), Byte($00), Byte($cd), Byte($67), Byte($45), Byte($45), Byte($10), Byte($00), Byte($00), Byte($00)], 0), ..
		TDisplayInitCommand.Create($67, [Byte($00), Byte($3c), Byte($00), Byte($00), Byte($00), Byte($01), Byte($54), Byte($10), Byte($32), Byte($98)], 0), ..
		TDisplayInitCommand.Create($74, [Byte($10), Byte($85), Byte($80), Byte($00), Byte($00), Byte($4e), Byte($00)], 0), ..
		TDisplayInitCommand.Create($98, [Byte($3e), Byte($07)], 0), ..
		TDisplayInitCommand.Create($35, Null, 0), ..
		TDisplayInitCommand.Create($11, Null, 150)]
End Function
?
