' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: ST77916 colour LCDs using the portable QSPI transport.
about: Panel geometry and initialization are separate from controller transfers.
End Rem
Module Embedded.Drivers.Displays.ST77916
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.QSPI
Import Embedded.Hardware.GPIO
Import Embedded.System.Time
Import "native/rgb565_wire.c"

Private
Extern "C"
	Function PackRGB565(dst:Byte Ptr, src:Byte Ptr, stride:Int, rowBytes:Int, rows:Int) = "bmx_st77916_pack_rgb565"
End Extern
Public

Rem
bbdoc: ST77916 panel-specific configuration.
End Rem
Type TST77916Config Extends TDisplayPanelConfig
	Rem
	bbdoc: Memory access register value, including scan direction and RGB/BGR order.
	End Rem
	Field memoryAccess:Byte
	Rem
	bbdoc: Creates the verified HD18004C18 360 by 360 round IPS preset.
	returns: An independently configurable panel description.
	End Rem
	Function HD18004C18:TST77916Config()
		Local config:TST77916Config = New TST77916Config
		config.width = 360
		config.height = 360
		config.recommendedBusHz = 4000000
		config.inverted = True
		config.initialization = HD18004C18Commands()
		Return config
	End Function
End Type

Rem
bbdoc: A QSPI ST77916 display with synchronous RGB565 presentation.
End Rem
Type TST77916Display Extends TDisplay
	Private
	Field bus:TQSPIBus
	Field config:TST77916Config
	Field displayWidth:Int
	Field displayHeight:Int
	Field columnOffset:Int
	Field rowOffset:Int
	Field queued:Int
	Field initialized:Int
	Field resetPin:UInt
	Field windowParams:Byte[4]
	Field transferBuffer:Byte[]
	Field capacity:Int
	Field direct:Int

	Public
	Rem
	bbdoc: Creates a display description for an open quad-SPI bus.
	param: Open QSPI bus.
	param: Panel-specific settings.
	param: Active-low hardware reset GPIO.
	param: Opt in to direct RGB565BE transfers with no wire staging allocation.
	Direct mode requires DMA-accessible, suitably aligned source addresses,
	and managed strip storage for queued transfers.
	returns: The display, or Null for invalid configuration.
	End Rem
	Function Create:TST77916Display(bus:TQSPIBus, config:TST77916Config, resetPin:UInt, direct:Int = False)
		If Not bus Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				config.width > 360 Or config.height > 360 Or config.columnOffset < 0 Or config.rowOffset < 0 Or ..
				config.columnOffset > 360 - config.width Or config.rowOffset > 360 - config.height Or ..
				Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Then Return Null
		If direct And Not bus.SupportsDirectQuad() Then Return Null
		Local display:TST77916Display = New TST77916Display
		display.bus = bus
		display.config = config
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.columnOffset = config.columnOffset
		display.rowOffset = config.rowOffset
		display.resetPin = resetPin
		Local capacity:Int = Min(bus.MaxTransferBytes(), config.width * config.height * 2)
		If capacity < config.width * 2 Then Return Null
		display.direct = direct
		display.capacity = capacity
		If Not direct Then display.transferBuffer = New Byte[capacity]
		If Not display.SetOrientation(config.orientation) Then Return Null
		Return display
	End Function

	Method Width:Int() Override
		Return displayWidth
	End Method

	Method Height:Int() Override
		Return displayHeight
	End Method

	Method PreferredPixelFormat:Int() Override
		If direct Then Return DisplayPixelFormatRGB565BE
		Return DisplayPixelFormatRGB565
	End Method

	Rem
	bbdoc: Resets the controller and applies the panel initialization sequence.
	returns: True when every command was transmitted.
	End Rem
	Method Initialize:Int()
		If queued Then Return False
		initialized = False
		If Not GPIOInit(resetPin) Or Not GPIOSetOutput(resetPin) Then Return False
		GPIOPut(resetPin, True)
		SleepMilliseconds(20)
		GPIOPut(resetPin, False)
		SleepMilliseconds(10)
		GPIOPut(resetPin, True)
		SleepMilliseconds(120)
		For Local entry:TDisplayInitCommand = EachIn config.initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local params:Byte Ptr
			If entry.parameters.length Then params = Varptr entry.parameters[0]
			If Not bus.Write($02, (UInt(entry.command) & $ff) Shl 8, params, entry.parameters.length, False) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Local format:Byte = $55
		If Not bus.Write($02, $3a00, Varptr format, 1, False) Then Return False
		Local access:Byte = config.memoryAccess
		If Not bus.Write($02, $3600, Varptr access, 1, False) Then Return False
		If config.inverted Then
			If Not Command($21) Then Return False
		Else
			If Not Command($20) Then Return False
		End If
		initialized = Command($29)
		Return initialized
	End Method

	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
		If enabled Then Return Command($29)
		Return Command($28)
	End Method

	Rem
	bbdoc: Reads a controller register for diagnostics.
	param: The eight-bit register command.
	param: Destination pointer.
	param: The number of bytes to read after the dummy byte.
	returns: True when the transport transaction completed.
	about: Register values depend on the selected controller command page.
	End Rem
	Method ReadRegister:Int(command:Byte, destination:Byte Ptr, length:Int)
		If Not initialized Or Not destination Or length <= 0 Then Return False
		Return bus.Read($0b, (UInt(command) & $ff) Shl 8, destination, length, 8)
	End Method

	Rem
	bbdoc: Synchronously sends a clipped RGB565 rectangle using QSPI.
	param: Pointer to the complete raster.
	param: Row stride in bytes.
	param: Pixel format, which must be DisplayPixelFormatRGB565.
	param: Requested left edge.
	param: Requested top edge.
	param: Requested width.
	param: Requested height.
	returns: True on success, or a DisplayError value.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or stride < displayWidth * 2 Or width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> PreferredPixelFormat() Then Return DisplayErrorUnsupportedFormat
		Local x0:Int = Max(0, x)
		Local y0:Int = Max(0, y)
		Local x1:Int = Min(displayWidth, x + width)
		Local y1:Int = Min(displayHeight, y + height)
		If x1 <= x0 Or y1 <= y0 Then Return DisplayErrorInvalidArgument
		Return Transfer(pixels + y0 * stride + x0 * 2, stride, x0, y0, x1 - x0, y1 - y0, False)
	End Method

	Method Capabilities:Int() Override
		Local flags:Int = DisplayCapabilityPartialPresent | DisplayCapabilityLocalPresent
		If bus And bus.SupportsQueuedQuad() Then flags :| DisplayCapabilityQueuedLocalPresent
		Return flags
	End Method

	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If format <> PreferredPixelFormat() Then Return DisplayErrorUnsupportedFormat
		Return Transfer(pixels, stride, x, y, width, height, False)
	End Method

	Method BeginLocalRegion:Int(buffer:TDisplayBuffer, x:Int, y:Int, width:Int, height:Int) Override
		If Not bus Or Not bus.SupportsQueuedQuad() Then Return DisplayErrorUnsupportedOperation
		If Not buffer Or width > buffer.Width() Or height > buffer.Height() Then Return DisplayErrorInvalidArgument
		If buffer.Format() <> PreferredPixelFormat() Then Return DisplayErrorUnsupportedFormat
		Local source:Byte[]
		If direct Then
			source = buffer.Bytes()
			If Not source Or buffer.Pixels() <> Varptr source[0] Then Return DisplayErrorUnsupportedOperation
		End If
		Return Transfer(buffer.Pixels(), buffer.Stride(), x, y, width, height, True, source)
	End Method

	Method FinishLocalRegion:Int() Override
		If Not queued Then Return DisplayErrorInvalidArgument
		queued = False
		If bus.FinishWrite() Then Return True
		Return DisplayErrorGeneric
	End Method

	Private
	Method Transfer:Int(pixels:Byte Ptr, stride:Int, x:Int, y:Int, width:Int, height:Int, queueLast:Int, source:Byte[] = Null)
		If queued Or Not initialized Or Not pixels Or x < 0 Or y < 0 Or width <= 0 Or height <= 0 Or ..
				width > displayWidth - x Or height > displayHeight - y Or stride < width * 2 Then Return DisplayErrorInvalidArgument
		Local rowBytes:Int = width * 2
		Local rowsPerTransfer:Int = capacity / rowBytes
		If direct Then
			If stride <> rowBytes Then
				rowsPerTransfer = 1
			Else If rowsPerTransfer < height And (stride & 3) And rowsPerTransfer > 1 Then
				rowsPerTransfer :- rowsPerTransfer Mod 2
			End If
		End If
		For Local py:Int = 0 Until height Step rowsPerTransfer
			Local rows:Int = Min(rowsPerTransfer, height - py)
			Local length:Int = rowBytes * rows
			Local payload:Byte Ptr = pixels + Size_T(py) * stride
			If Not direct Then
				PackRGB565(Varptr transferBuffer[0], payload, stride, rowBytes, rows)
				payload = Varptr transferBuffer[0]
			End If
			If Not Window($2a, columnOffset + x, columnOffset + x + width - 1) Or ..
					Not Window($2b, rowOffset + y + py, rowOffset + y + py + rows - 1) Then Return DisplayErrorGeneric
			If queueLast And py + rows = height Then
				If direct Then
					If Not bus.BeginQuadWriteRange($32, $2c00, source, py * stride, length) Then Return DisplayErrorGeneric
				Else If Not bus.BeginQuadWrite($32, $2c00, transferBuffer, length) Then
					Return DisplayErrorGeneric
				End If
				queued = True
				Return True
			End If
			If direct Then
				If Not bus.WriteDirectQuad($32, $2c00, payload, length) Then Return DisplayErrorGeneric
			Else If Not bus.Write($32, $2c00, payload, length, True) Then
				Return DisplayErrorGeneric
			End If
		Next
		Return True
	End Method

	Private
	Method Command:Int(command:Byte)
		Return bus.Write($02, (UInt(command) & $ff) Shl 8, Null, 0, False)
	End Method

	Method Window:Int(command:Byte, first:Int, last:Int)
		windowParams[0] = Byte(first Shr 8)
		windowParams[1] = Byte(first)
		windowParams[2] = Byte(last Shr 8)
		windowParams[3] = Byte(last)
		Return bus.Write($02, (UInt(command) & $ff) Shl 8, Varptr windowParams[0], 4, False)
	End Method
End Type

Private
' Panel register data adapted from Arduino_GFX's HD18004C18 initialization.
' https://github.com/moononournation/Arduino_GFX/blob/master/src/display/Arduino_ST77916.h
' See ARDUINO_GFX_LICENSE.txt for the upstream BSD license.
Function HD18004C18Commands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($01, Null, 120), ..
		TDisplayInitCommand.Create($F0, [Byte($28)], 0), ..
		TDisplayInitCommand.Create($F2, [Byte($28)], 0), ..
		TDisplayInitCommand.Create($73, [Byte($F0)], 0), ..
		TDisplayInitCommand.Create($76, [Byte($0F)], 0), ..
		TDisplayInitCommand.Create($7C, [Byte($D1)], 0), ..
		TDisplayInitCommand.Create($83, [Byte($E0)], 0), ..
		TDisplayInitCommand.Create($84, [Byte($61)], 0), ..
		TDisplayInitCommand.Create($F2, [Byte($82)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($F1, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($B0, [Byte($52)], 0), ..
		TDisplayInitCommand.Create($B1, [Byte($49)], 0), ..
		TDisplayInitCommand.Create($B2, [Byte($24)], 0), ..
		TDisplayInitCommand.Create($B3, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($B4, [Byte($66)], 0), ..
		TDisplayInitCommand.Create($B5, [Byte($44)], 0), ..
		TDisplayInitCommand.Create($B6, [Byte($C5)], 0), ..
		TDisplayInitCommand.Create($B7, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($B8, [Byte($86)], 0), ..
		TDisplayInitCommand.Create($B9, [Byte($15)], 0), ..
		TDisplayInitCommand.Create($BA, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BB, [Byte($08)], 0), ..
		TDisplayInitCommand.Create($BC, [Byte($08)], 0), ..
		TDisplayInitCommand.Create($BD, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BF, [Byte($07)], 0), ..
		TDisplayInitCommand.Create($C0, [Byte($80)], 0), ..
		TDisplayInitCommand.Create($C1, [Byte($10)], 0), ..
		TDisplayInitCommand.Create($C2, [Byte($37)], 0), ..
		TDisplayInitCommand.Create($C3, [Byte($80)], 0), ..
		TDisplayInitCommand.Create($C4, [Byte($10)], 0), ..
		TDisplayInitCommand.Create($C5, [Byte($37)], 0), ..
		TDisplayInitCommand.Create($C6, [Byte($A9)], 0), ..
		TDisplayInitCommand.Create($C7, [Byte($41)], 0), ..
		TDisplayInitCommand.Create($C8, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($C9, [Byte($A9)], 0), ..
		TDisplayInitCommand.Create($CA, [Byte($41)], 0), ..
		TDisplayInitCommand.Create($CB, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($CC, [Byte($7F)], 0), ..
		TDisplayInitCommand.Create($CD, [Byte($7F)], 0), ..
		TDisplayInitCommand.Create($CE, [Byte($FF)], 0), ..
		TDisplayInitCommand.Create($D0, [Byte($91)], 0), ..
		TDisplayInitCommand.Create($D1, [Byte($68)], 0), ..
		TDisplayInitCommand.Create($D2, [Byte($68)], 0), ..
		TDisplayInitCommand.Create($F5, [Byte($00), Byte($A5)], 0), ..
		TDisplayInitCommand.Create($F1, [Byte($10)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($E0, [Byte($F0), Byte($0E), Byte($15), Byte($0A), Byte($0B), Byte($07), Byte($3E), Byte($43), Byte($53), Byte($39), Byte($17), Byte($17), Byte($35), Byte($38)], 0), ..
		TDisplayInitCommand.Create($E1, [Byte($F0), Byte($0D), Byte($15), Byte($0A), Byte($0A), Byte($06), Byte($3D), Byte($33), Byte($52), Byte($39), Byte($16), Byte($16), Byte($35), Byte($37)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($10)], 0), ..
		TDisplayInitCommand.Create($F3, [Byte($10)], 0), ..
		TDisplayInitCommand.Create($E0, [Byte($09)], 0), ..
		TDisplayInitCommand.Create($E1, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($E2, [Byte($03)], 0), ..
		TDisplayInitCommand.Create($E3, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($E4, [Byte($E0)], 0), ..
		TDisplayInitCommand.Create($E5, [Byte($06)], 0), ..
		TDisplayInitCommand.Create($E6, [Byte($21)], 0), ..
		TDisplayInitCommand.Create($E7, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($E8, [Byte($05)], 0), ..
		TDisplayInitCommand.Create($E9, [Byte($82)], 0), ..
		TDisplayInitCommand.Create($EA, [Byte($DE)], 0), ..
		TDisplayInitCommand.Create($EB, [Byte($C0)], 0), ..
		TDisplayInitCommand.Create($EC, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($ED, [Byte($84)], 0), ..
		TDisplayInitCommand.Create($EE, [Byte($FF)], 0), ..
		TDisplayInitCommand.Create($EF, [Byte($71)], 0), ..
		TDisplayInitCommand.Create($F8, [Byte($FF)], 0), ..
		TDisplayInitCommand.Create($F9, [Byte($50)], 0), ..
		TDisplayInitCommand.Create($FA, [Byte($FF)], 0), ..
		TDisplayInitCommand.Create($FB, [Byte($F3)], 0), ..
		TDisplayInitCommand.Create($FC, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($FD, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($FE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($FF, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($60, [Byte($42)], 0), ..
		TDisplayInitCommand.Create($61, [Byte($DF)], 0), ..
		TDisplayInitCommand.Create($62, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($63, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($64, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($65, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($66, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($67, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($68, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($69, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($6A, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($6B, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($70, [Byte($42)], 0), ..
		TDisplayInitCommand.Create($71, [Byte($DF)], 0), ..
		TDisplayInitCommand.Create($72, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($73, [Byte($40)], 0), ..
		TDisplayInitCommand.Create($74, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($75, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($76, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($77, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($78, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($79, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($7A, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($7B, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($80, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($81, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($82, [Byte($04)], 0), ..
		TDisplayInitCommand.Create($83, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($84, [Byte($DC)], 0), ..
		TDisplayInitCommand.Create($85, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($86, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($87, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($88, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($89, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($8A, [Byte($06)], 0), ..
		TDisplayInitCommand.Create($8B, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($8C, [Byte($DE)], 0), ..
		TDisplayInitCommand.Create($8D, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($8E, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($8F, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($90, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($91, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($92, [Byte($08)], 0), ..
		TDisplayInitCommand.Create($93, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($94, [Byte($E0)], 0), ..
		TDisplayInitCommand.Create($95, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($96, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($97, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($98, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($99, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($9A, [Byte($0A)], 0), ..
		TDisplayInitCommand.Create($9B, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($9C, [Byte($E2)], 0), ..
		TDisplayInitCommand.Create($9D, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($9E, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($9F, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($A0, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($A1, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($A2, [Byte($03)], 0), ..
		TDisplayInitCommand.Create($A3, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($A4, [Byte($DB)], 0), ..
		TDisplayInitCommand.Create($A5, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($A6, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($A7, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($A8, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($A9, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($AA, [Byte($05)], 0), ..
		TDisplayInitCommand.Create($AB, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($AC, [Byte($DD)], 0), ..
		TDisplayInitCommand.Create($AD, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($AE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($AF, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B0, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($B1, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B2, [Byte($07)], 0), ..
		TDisplayInitCommand.Create($B3, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($B4, [Byte($DF)], 0), ..
		TDisplayInitCommand.Create($B5, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B6, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B7, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($B8, [Byte($48)], 0), ..
		TDisplayInitCommand.Create($B9, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BA, [Byte($09)], 0), ..
		TDisplayInitCommand.Create($BB, [Byte($02)], 0), ..
		TDisplayInitCommand.Create($BC, [Byte($E1)], 0), ..
		TDisplayInitCommand.Create($BD, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BE, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($BF, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($C0, [Byte($65)], 0), ..
		TDisplayInitCommand.Create($C1, [Byte($74)], 0), ..
		TDisplayInitCommand.Create($C2, [Byte($47)], 0), ..
		TDisplayInitCommand.Create($C3, [Byte($56)], 0), ..
		TDisplayInitCommand.Create($C4, [Byte($AA)], 0), ..
		TDisplayInitCommand.Create($C5, [Byte($11)], 0), ..
		TDisplayInitCommand.Create($C6, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($C7, [Byte($2A)], 0), ..
		TDisplayInitCommand.Create($C8, [Byte($A2)], 0), ..
		TDisplayInitCommand.Create($C9, [Byte($33)], 0), ..
		TDisplayInitCommand.Create($D0, [Byte($65)], 0), ..
		TDisplayInitCommand.Create($D1, [Byte($74)], 0), ..
		TDisplayInitCommand.Create($D2, [Byte($47)], 0), ..
		TDisplayInitCommand.Create($D3, [Byte($56)], 0), ..
		TDisplayInitCommand.Create($D4, [Byte($AA)], 0), ..
		TDisplayInitCommand.Create($D5, [Byte($11)], 0), ..
		TDisplayInitCommand.Create($D6, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($D7, [Byte($2A)], 0), ..
		TDisplayInitCommand.Create($D8, [Byte($A2)], 0), ..
		TDisplayInitCommand.Create($D9, [Byte($33)], 0), ..
		TDisplayInitCommand.Create($F3, [Byte($01)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($4D, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($4E, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($4F, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($4C, [Byte($01)], 10), ..
		TDisplayInitCommand.Create($4C, [Byte($00)], 10), ..
		TDisplayInitCommand.Create($3A, [Byte($55)], 0), ..
		TDisplayInitCommand.Create($F0, [Byte($00)], 0), ..
		TDisplayInitCommand.Create($44, [Byte($67), Byte($01)], 0), ..
		TDisplayInitCommand.Create($2A, [Byte($00), Byte($00), Byte($01), Byte($67)], 0), ..
		TDisplayInitCommand.Create($2B, [Byte($00), Byte($00), Byte($01), Byte($67)], 0), ..
		TDisplayInitCommand.Create($21, Null, 0), ..
		TDisplayInitCommand.Create($11, Null, 120), ..
		TDisplayInitCommand.Create($3A, [Byte($55)], 0), ..
		TDisplayInitCommand.Create($36, [Byte($08)], 0), ..
		TDisplayInitCommand.Create($29, Null, 20)]
End Function
?
