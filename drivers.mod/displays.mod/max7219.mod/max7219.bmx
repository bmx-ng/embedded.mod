' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Daisy-chained MAX7219 LED matrices using portable SPI.
about: Each chip drives one 8x8 tile. The panel description maps the chain
to a rectangular raster and describes each tile's digit and segment wiring.
End Rem
Module Embedded.Drivers.Displays.MAX7219
?embedded

Import Embedded.Drivers.Display
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time

Rem
bbdoc: Position and wiring of one 8x8 matrix in a MAX7219 chain.
about: The default mapping sends top-to-bottom rows to digits 0 through 7
and maps left-to-right pixels to bits 7 through 0. Swap axes first, then
reverse digits or segments as needed for the PCB and mounting.
End Rem
Type TMAX7219Tile
	Field column:Int
	Field row:Int
	Field swapAxes:Int
	Field reverseDigits:Int
	Field reverseSegments:Int
End Type

Rem
bbdoc: Geometry and startup intensity for a chained matrix panel.
End Rem
Type TMAX7219Config
	Field columns:Int
	Field rows:Int
	Field orientation:Int
	Field intensity:Int = 0
	Field recommendedBusHz:UInt = 1000000
	' Tiles are ordered from the device at DIN to the farthest device.
	Field tiles:TMAX7219Tile[]

	Rem
	bbdoc: Creates a rectangular layout with the chain running left to right, then top to bottom.
	about: Adjust each tile's position and wiring to match the physical chain.
	End Rem
	Function Grid:TMAX7219Config(columns:Int, rows:Int)
		If columns <= 0 Or rows <= 0 Or Long(columns) * rows > 256 Then Return Null
		Local config:TMAX7219Config = New TMAX7219Config
		config.columns = columns
		config.rows = rows
		config.tiles = New TMAX7219Tile[columns * rows]
		For Local index:Int = 0 Until config.tiles.length
			Local tile:TMAX7219Tile = New TMAX7219Tile
			tile.column = index Mod columns
			tile.row = index / columns
			config.tiles[index] = tile
		Next
		Return config
	End Function
End Type

Rem
bbdoc: A framebuffer display backed by a chain of MAX7219 matrix tiles.
End Rem
Type TMAX7219Display Extends TDisplay
	Private
	Const DecodeMode:Int = $09
	Const IntensityRegister:Int = $0a
	Const ScanLimit:Int = $0b
	Const Shutdown:Int = $0c
	Const DisplayTest:Int = $0f

	Field controller:Int
	Field chipSelectPin:UInt
	Field displayWidth:Int
	Field displayHeight:Int
	Field intensity:Int
	Field initialized:Int
	Field tiles:TMAX7219Tile[]
	Field transfer:Byte[]

	Public
	Rem
	bbdoc: Creates a display using a caller-initialized SPI controller and active-low LOAD GPIO.
	returns: A display description or Null for invalid settings.
	End Rem
	Function Create:TMAX7219Display(controller:Int, chipSelectPin:UInt, config:TMAX7219Config)
		If Not config Or controller < 0 Or controller >= SPIControllerCount() Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Or ..
				config.intensity < 0 Or config.intensity > 15 Then Return Null
		Local display:TMAX7219Display = New TMAX7219Display
		Local layout:TMAX7219Config = TMAX7219Config.Grid(config.columns, config.rows)
		If Not layout Or config.tiles.length <> layout.tiles.length Then Return Null
		Local occupied:Byte[] = New Byte[config.tiles.length]
		For Local index:Int = 0 Until config.tiles.length
			Local source:TMAX7219Tile = config.tiles[index]
			If Not source Or source.column < 0 Or source.column >= config.columns Or ..
					source.row < 0 Or source.row >= config.rows Then Return Null
			Local position:Int = source.row * config.columns + source.column
			If occupied[position] Then Return Null
			occupied[position] = 1
			Local tile:TMAX7219Tile = layout.tiles[index]
			tile.column = source.column
			tile.row = source.row
			tile.swapAxes = source.swapAxes
			tile.reverseDigits = source.reverseDigits
			tile.reverseSegments = source.reverseSegments
		Next

		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.displayWidth = config.columns * 8
		display.displayHeight = config.rows * 8
		display.intensity = config.intensity
		display.tiles = layout.tiles
		display.transfer = New Byte[2 * display.tiles.length]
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
		Return DisplayPixelFormatMono1
	End Method

	Method Capabilities:Int() Override
		Return 0
	End Method

	Rem
	bbdoc: Configures the chain for eight scanned digits per chip and clears all LEDs.
	End Rem
	Method Initialize:Int()
		initialized = False
		Local busHz:UInt = SPIGetBaudrate(controller)
		If Not busHz Or busHz > 10000000 Then Return False
		If Not GPIOInit(chipSelectPin) Or Not GPIOSetOutput(chipSelectPin) Or ..
				Not GPIOPut(chipSelectPin, True) Or ..
				Not SPISetFormat(controller, 8, SPIClockPolarity0, SPIClockPhase0, SPIBitOrderMSBFirst) Then Return False
		If Not Broadcast(DisplayTest, 0) Or Not Broadcast(Shutdown, 0) Or ..
				Not Broadcast(DecodeMode, 0) Or Not Broadcast(ScanLimit, 7) Or ..
				Not Broadcast(IntensityRegister, intensity) Then Return False
		For Local digit:Int = 1 To 8
			If Not Broadcast(digit, 0) Then Return False
		Next
		initialized = Broadcast(Shutdown, 1)
		Return initialized
	End Method

	Rem
	bbdoc: Sets the chain-wide brightness from 0 (minimum lit intensity) to 15.
	End Rem
	Method SetIntensity:Int(level:Int)
		If Not initialized Or level < 0 Or level > 15 Then Return False
		If Not Broadcast(IntensityRegister, level) Then Return False
		intensity = level
		Return True
	End Method

	Method SetEnabled:Int(enabled:Int) Override
		Return initialized And Broadcast(Shutdown, Int(enabled <> 0))
	End Method

	Rem
	bbdoc: Presents the complete Mono1 raster when the requested region intersects it.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or stride < displayWidth / 8 Or width <= 0 Or height <= 0 Or ..
				x >= displayWidth Or y >= displayHeight Or Long(x) + width <= 0 Or Long(y) + height <= 0 Then ..
			Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		For Local digit:Int = 0 Until 8
			For Local index:Int = 0 Until tiles.length
				Local tile:TMAX7219Tile = tiles[index]
				' The first word travels to the farthest device before LOAD rises.
				Local offset:Int = 2 * (tiles.length - 1 - index)
				transfer[offset] = Byte(digit + 1)
				transfer[offset + 1] = ReadDigit(pixels, stride, tile, digit)
			Next
			If Not Latch() Then Return DisplayErrorGeneric
		Next
		Return True
	End Method

	Private
	Function ReadDigit:Byte(pixels:Byte Ptr, stride:Int, tile:TMAX7219Tile, digit:Int)
		If tile.reverseDigits Then digit = 7 - digit
		Local origin:Byte Ptr = pixels + Long(tile.row * 8) * stride + tile.column
		Local value:Int
		If tile.swapAxes Then
			Local mask:Int = $80 Shr digit
			For Local row:Int = 0 Until 8
				value = (value Shl 1) | Int((origin[Long(row) * stride] & mask) <> 0)
			Next
		Else
			value = origin[Long(digit) * stride]
		End If
		If tile.reverseSegments Then
			value = ((value & $55) Shl 1) | ((value Shr 1) & $55)
			value = ((value & $33) Shl 2) | ((value Shr 2) & $33)
			value = (value Shl 4) | (value Shr 4)
		End If
		Return Byte(value)
	End Function

	Method Broadcast:Int(address:Int, value:Int)
		For Local offset:Int = 0 Until transfer.length Step 2
			transfer[offset] = Byte(address)
			transfer[offset + 1] = Byte(value)
		Next
		Return Latch()
	End Method

	Method Latch:Int()
		If Not GPIOPut(chipSelectPin, False) Then Return False
		Local written:Int = SPIWriteBlocking(controller, Varptr transfer[0], transfer.length)
		Local latched:Int = GPIOPut(chipSelectPin, True)
		' MAX7219 requires time from LOAD rising to the next clock edge.
		SleepMicroseconds(1)
		Return latched And written = transfer.length
	End Method
End Type
?
