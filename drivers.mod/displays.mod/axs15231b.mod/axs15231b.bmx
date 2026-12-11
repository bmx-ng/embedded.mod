' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: AXS15231B LCDs over the portable quad-SPI bus.
about: The QSPI display expects a complete RGB565 frame beginning at row zero.
End Rem
Module Embedded.Drivers.Displays.AXS15231B
?embedded

Import Embedded.Drivers.Display
Import Embedded.Drivers.Display.Panel
Import Embedded.Hardware.QSPI
Import Embedded.System.Time

Rem
bbdoc: Panel geometry, scan direction and initialization for an AXS15231B LCD.
End Rem
Type TAXS15231BConfig Extends TDisplayPanelConfig
	Field memoryAccess:Byte

	Rem
	bbdoc: Creates the 320x480 LCD configuration for the Guition JC3248W535C.
	End Rem
	Function JC3248W535C:TAXS15231BConfig()
		Local config:TAXS15231BConfig = New TAXS15231BConfig
		config.width = 320
		config.height = 480
		config.recommendedBusHz = 10000000
		config.initialization = JC3248W535CCommands()
		Return config
	End Function
End Type

Rem
bbdoc: Synchronous, full-frame AXS15231B QSPI display.
End Rem
Type TAXS15231BDisplay Extends TDisplay
	Private
	Field bus:TQSPIBus
	Field config:TAXS15231BConfig
	Field displayWidth:Int
	Field displayHeight:Int
	Field columnOffset:Int
	Field transfer:Byte[]
	Field alternateTransfer:Byte[]
	Field initialized:Int

	Public
	Rem
	bbdoc: Creates a display using an open QSPI bus.
	about: QSPI frame transfers start at native row zero. Rotation is handled by the drawing API.
	Double buffering overlaps preparation of the next strip with the current
	DMA write. It requires a queued QSPI bus and DMA-accessible managed arrays.
	End Rem
	Function Create:TAXS15231BDisplay(bus:TQSPIBus, config:TAXS15231BConfig, doubleBuffered:Int = False)
		If Not bus Or Not config Or config.width <= 0 Or config.height <= 0 Or ..
				config.columnOffset < 0 Or Long(config.width) + config.columnOffset > 65536 Or ..
				config.rowOffset <> 0 Or (config.memoryAccess & $20) Then Return Null
		Local rowBytes:Int = config.width * 2
		Local rowsPerTransfer:Int = Min(4092, bus.MaxTransferBytes()) / rowBytes
		If rowsPerTransfer <= 0 Then Return Null
		If doubleBuffered And (Not bus.SupportsQueuedQuad() Or (rowBytes & 3)) Then Return Null

		Local display:TAXS15231BDisplay = New TAXS15231BDisplay
		display.bus = bus
		display.config = config
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.columnOffset = config.columnOffset
		display.transfer = New Byte[rowsPerTransfer * rowBytes]
		If doubleBuffered Then display.alternateTransfer = New Byte[display.transfer.length]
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
		Return DisplayPixelFormatRGB565
	End Method

	Method Capabilities:Int() Override
		Return 0
	End Method

	Rem
	bbdoc: Resets and configures the LCD in RGB565 mode.
	End Rem
	Method Initialize:Int()
		initialized = False
		If Not Command($01) Then Return False
		SleepMilliseconds(120)
		If Not Command($11) Then Return False
		SleepMilliseconds(100)
		Local access:Byte = config.memoryAccess
		Local format:Byte = $55
		If Not Command($36, Varptr access, 1) Or Not Command($3a, Varptr format, 1) Then Return False
		For Local entry:TDisplayInitCommand = EachIn config.initialization
			If Not entry Or entry.delayMilliseconds < 0 Then Return False
			Local data:Byte Ptr
			If entry.parameters.length Then data = Varptr entry.parameters[0]
			If Not Command(entry.command, data, entry.parameters.length) Then Return False
			If entry.delayMilliseconds Then SleepMilliseconds(UInt(entry.delayMilliseconds))
		Next
		Local inversion:Byte = $20
		If config.inverted Then inversion = $21
		If Not Command(inversion) Or Not Command($29) Then Return False
		SleepMilliseconds(120)
		initialized = True
		Return True
	End Method

	Method SetEnabled:Int(enabled:Int) Override
		If Not initialized Then Return False
		If enabled Then Return Command($29)
		Return Command($28)
	End Method

	Rem
	bbdoc: Presents a complete RGB565 or RGB565BE frame if the requested rectangle intersects it.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or stride < displayWidth * 2 Or width <= 0 Or height <= 0 Or ..
				x >= displayWidth Or y >= displayHeight Or Long(x) + width <= 0 Or Long(y) + height <= 0 Then ..
			Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatRGB565 And format <> DisplayPixelFormatRGB565BE Then Return DisplayErrorUnsupportedFormat

		Local lastColumn:Int = columnOffset + displayWidth - 1
		Local columns:Byte[4]
		columns[0] = Byte(columnOffset Shr 8)
		columns[1] = Byte(columnOffset)
		columns[2] = Byte(lastColumn Shr 8)
		columns[3] = Byte(lastColumn)
		If Not Command($2a, Varptr columns[0], 4) Then Return DisplayErrorGeneric

		Local rowBytes:Int = displayWidth * 2
		Local rowsPerTransfer:Int = transfer.length / rowBytes
		Local address:UInt = $2c00
		Local staging:Byte[] = transfer
		Local alternate:Byte[] = alternateTransfer
		For Local firstRow:Int = 0 Until displayHeight Step rowsPerTransfer
			Local rowCount:Int = Min(rowsPerTransfer, displayHeight - firstRow)
			Local length:Int = rowCount * rowBytes
			Local source:Byte Ptr = pixels + Long(firstRow) * stride
			PackStrip(Varptr staging[0], source, stride, rowBytes, rowCount, format)
			If alternate Then
				If firstRow And Not bus.FinishWrite() Then Return DisplayErrorGeneric
				If Not bus.BeginQuadWrite($32, address, staging, length) Then Return DisplayErrorGeneric
				Local completed:Byte[] = alternate
				alternate = staging
				staging = completed
			Else
				If Not bus.Write($32, address, Varptr staging[0], length, True) Then Return DisplayErrorGeneric
			End If
			address = $3c00
		Next
		If alternate And Not bus.FinishWrite() Then Return DisplayErrorGeneric
		Return True
	End Method

	Private
	Function PackStrip(destination:Byte Ptr, source:Byte Ptr, stride:Int, rowBytes:Int, rows:Int, format:Int)
		If format = DisplayPixelFormatRGB565BE Then
			If stride = rowBytes Then
				MemCopy(destination, source, Size_T(rowBytes * rows))
			Else
				For Local row:Int = 0 Until rows
					MemCopy(destination + row * rowBytes, source + Long(row) * stride, Size_T(rowBytes))
				Next
			End If
			Return
		End If
		For Local row:Int = 0 Until rows
			Local input:Byte Ptr = source + Long(row) * stride
			Local output:Byte Ptr = destination + row * rowBytes
			For Local column:Int = 0 Until rowBytes Step 2
				output[column] = input[column + 1]
				output[column + 1] = input[column]
			Next
		Next
	End Function

	Method Command:Int(command:Byte, data:Byte Ptr = Null, length:Int = 0)
		Return bus.Write($02, (UInt(command) & $ff) Shl 8, data, length, False)
	End Method
End Type

Private
' Panel register settings from the JC3248W535 BSP.
' https://github.com/kotchasaan/Ford_OBD2_Smart_Gauge/blob/v1.1/esp_bsp.c
Function JC3248W535CCommands:TDisplayInitCommand[]()
	Return [..
		TDisplayInitCommand.Create($BB, [Byte($00), Byte($00), Byte($00), Byte($00), Byte($00), Byte($00), Byte($5A), Byte($A5)]), ..
		TDisplayInitCommand.Create($A0, [Byte($C0), Byte($10), Byte($00), Byte($02), Byte($00), Byte($00), Byte($04), Byte($3F), ..
			Byte($20), Byte($05), Byte($3F), Byte($3F), Byte($00), Byte($00), Byte($00), Byte($00), ..
			Byte($00)]), ..
		TDisplayInitCommand.Create($A2, [Byte($30), Byte($3C), Byte($24), Byte($14), Byte($D0), Byte($20), Byte($FF), Byte($E0), ..
			Byte($40), Byte($19), Byte($80), Byte($80), Byte($80), Byte($20), Byte($F9), Byte($10), ..
			Byte($02), Byte($FF), Byte($FF), Byte($F0), Byte($90), Byte($01), Byte($32), Byte($A0), ..
			Byte($91), Byte($E0), Byte($20), Byte($7F), Byte($FF), Byte($00), Byte($5A)]), ..
		TDisplayInitCommand.Create($D0, [Byte($E0), Byte($40), Byte($51), Byte($24), Byte($08), Byte($05), Byte($10), Byte($01), ..
			Byte($20), Byte($15), Byte($42), Byte($C2), Byte($22), Byte($22), Byte($AA), Byte($03), ..
			Byte($10), Byte($12), Byte($60), Byte($14), Byte($1E), Byte($51), Byte($15), Byte($00), ..
			Byte($8A), Byte($20), Byte($00), Byte($03), Byte($3A), Byte($12)]), ..
		TDisplayInitCommand.Create($A3, [Byte($A0), Byte($06), Byte($AA), Byte($00), Byte($08), Byte($02), Byte($0A), Byte($04), ..
			Byte($04), Byte($04), Byte($04), Byte($04), Byte($04), Byte($04), Byte($04), Byte($04), ..
			Byte($04), Byte($04), Byte($04), Byte($00), Byte($55), Byte($55)]), ..
		TDisplayInitCommand.Create($C1, [Byte($31), Byte($04), Byte($02), Byte($02), Byte($71), Byte($05), Byte($24), Byte($55), ..
			Byte($02), Byte($00), Byte($41), Byte($00), Byte($53), Byte($FF), Byte($FF), Byte($FF), ..
			Byte($4F), Byte($52), Byte($00), Byte($4F), Byte($52), Byte($00), Byte($45), Byte($3B), ..
			Byte($0B), Byte($02), Byte($0D), Byte($00), Byte($FF), Byte($40)]), ..
		TDisplayInitCommand.Create($C3, [Byte($00), Byte($00), Byte($00), Byte($50), Byte($03), Byte($00), Byte($00), Byte($00), ..
			Byte($01), Byte($80), Byte($01)]), ..
		TDisplayInitCommand.Create($C4, [Byte($00), Byte($24), Byte($33), Byte($80), Byte($00), Byte($EA), Byte($64), Byte($32), ..
			Byte($C8), Byte($64), Byte($C8), Byte($32), Byte($90), Byte($90), Byte($11), Byte($06), ..
			Byte($DC), Byte($FA), Byte($00), Byte($00), Byte($80), Byte($FE), Byte($10), Byte($10), ..
			Byte($00), Byte($0A), Byte($0A), Byte($44), Byte($50)]), ..
		TDisplayInitCommand.Create($C5, [Byte($18), Byte($00), Byte($00), Byte($03), Byte($FE), Byte($3A), Byte($4A), Byte($20), ..
			Byte($30), Byte($10), Byte($88), Byte($DE), Byte($0D), Byte($08), Byte($0F), Byte($0F), ..
			Byte($01), Byte($3A), Byte($4A), Byte($20), Byte($10), Byte($10), Byte($00)]), ..
		TDisplayInitCommand.Create($C6, [Byte($05), Byte($0A), Byte($05), Byte($0A), Byte($00), Byte($E0), Byte($2E), Byte($0B), ..
			Byte($12), Byte($22), Byte($12), Byte($22), Byte($01), Byte($03), Byte($00), Byte($3F), ..
			Byte($6A), Byte($18), Byte($C8), Byte($22)]), ..
		TDisplayInitCommand.Create($C7, [Byte($50), Byte($32), Byte($28), Byte($00), Byte($A2), Byte($80), Byte($8F), Byte($00), ..
			Byte($80), Byte($FF), Byte($07), Byte($11), Byte($9C), Byte($67), Byte($FF), Byte($24), ..
			Byte($0C), Byte($0D), Byte($0E), Byte($0F)]), ..
		TDisplayInitCommand.Create($C9, [Byte($33), Byte($44), Byte($44), Byte($01)]), ..
		TDisplayInitCommand.Create($CF, [Byte($2C), Byte($1E), Byte($88), Byte($58), Byte($13), Byte($18), Byte($56), Byte($18), ..
			Byte($1E), Byte($68), Byte($88), Byte($00), Byte($65), Byte($09), Byte($22), Byte($C4), ..
			Byte($0C), Byte($77), Byte($22), Byte($44), Byte($AA), Byte($55), Byte($08), Byte($08), ..
			Byte($12), Byte($A0), Byte($08)]), ..
		TDisplayInitCommand.Create($D5, [Byte($40), Byte($8E), Byte($8D), Byte($01), Byte($35), Byte($04), Byte($92), Byte($74), ..
			Byte($04), Byte($92), Byte($74), Byte($04), Byte($08), Byte($6A), Byte($04), Byte($46), ..
			Byte($03), Byte($03), Byte($03), Byte($03), Byte($82), Byte($01), Byte($03), Byte($00), ..
			Byte($E0), Byte($51), Byte($A1), Byte($00), Byte($00), Byte($00)]), ..
		TDisplayInitCommand.Create($D6, [Byte($10), Byte($32), Byte($54), Byte($76), Byte($98), Byte($BA), Byte($DC), Byte($FE), ..
			Byte($93), Byte($00), Byte($01), Byte($83), Byte($07), Byte($07), Byte($00), Byte($07), ..
			Byte($07), Byte($00), Byte($03), Byte($03), Byte($03), Byte($03), Byte($03), Byte($03), ..
			Byte($00), Byte($84), Byte($00), Byte($20), Byte($01), Byte($00)]), ..
		TDisplayInitCommand.Create($D7, [Byte($03), Byte($01), Byte($0B), Byte($09), Byte($0F), Byte($0D), Byte($1E), Byte($1F), ..
			Byte($18), Byte($1D), Byte($1F), Byte($19), Byte($40), Byte($8E), Byte($04), Byte($00), ..
			Byte($20), Byte($A0), Byte($1F)]), ..
		TDisplayInitCommand.Create($D8, [Byte($02), Byte($00), Byte($0A), Byte($08), Byte($0E), Byte($0C), Byte($1E), Byte($1F), ..
			Byte($18), Byte($1D), Byte($1F), Byte($19)]), ..
		TDisplayInitCommand.Create($D9, [Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), ..
			Byte($1F), Byte($1F), Byte($1F), Byte($1F)]), ..
		TDisplayInitCommand.Create($DD, [Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), Byte($1F), ..
			Byte($1F), Byte($1F), Byte($1F), Byte($1F)]), ..
		TDisplayInitCommand.Create($DF, [Byte($44), Byte($73), Byte($4B), Byte($69), Byte($00), Byte($0A), Byte($02), Byte($90)]), ..
		TDisplayInitCommand.Create($E0, [Byte($3B), Byte($28), Byte($10), Byte($16), Byte($0C), Byte($06), Byte($11), Byte($28), ..
			Byte($5C), Byte($21), Byte($0D), Byte($35), Byte($13), Byte($2C), Byte($33), Byte($28), ..
			Byte($0D)]), ..
		TDisplayInitCommand.Create($E1, [Byte($37), Byte($28), Byte($10), Byte($16), Byte($0B), Byte($06), Byte($11), Byte($28), ..
			Byte($5C), Byte($21), Byte($0D), Byte($35), Byte($14), Byte($2C), Byte($33), Byte($28), ..
			Byte($0F)]), ..
		TDisplayInitCommand.Create($E2, [Byte($3B), Byte($07), Byte($12), Byte($18), Byte($0E), Byte($0D), Byte($17), Byte($35), ..
			Byte($44), Byte($32), Byte($0C), Byte($14), Byte($14), Byte($36), Byte($3A), Byte($2F), ..
			Byte($0D)]), ..
		TDisplayInitCommand.Create($E3, [Byte($37), Byte($07), Byte($12), Byte($18), Byte($0E), Byte($0D), Byte($17), Byte($35), ..
			Byte($44), Byte($32), Byte($0C), Byte($14), Byte($14), Byte($36), Byte($32), Byte($2F), ..
			Byte($0F)]), ..
		TDisplayInitCommand.Create($E4, [Byte($3B), Byte($07), Byte($12), Byte($18), Byte($0E), Byte($0D), Byte($17), Byte($39), ..
			Byte($44), Byte($2E), Byte($0C), Byte($14), Byte($14), Byte($36), Byte($3A), Byte($2F), ..
			Byte($0D)]), ..
		TDisplayInitCommand.Create($E5, [Byte($37), Byte($07), Byte($12), Byte($18), Byte($0E), Byte($0D), Byte($17), Byte($39), ..
			Byte($44), Byte($2E), Byte($0C), Byte($14), Byte($14), Byte($36), Byte($3A), Byte($2F), ..
			Byte($0F)]), ..
		TDisplayInitCommand.Create($A4, [Byte($85), Byte($85), Byte($95), Byte($82), Byte($AF), Byte($AA), Byte($AA), Byte($80), ..
			Byte($10), Byte($30), Byte($40), Byte($40), Byte($20), Byte($FF), Byte($60), Byte($30)]), ..
		TDisplayInitCommand.Create($A4, [Byte($85), Byte($85), Byte($95), Byte($85)]), ..
		TDisplayInitCommand.Create($BB, [Byte($00), Byte($00), Byte($00), Byte($00), Byte($00), Byte($00), Byte($00), Byte($00)]), ..
		TDisplayInitCommand.Create($13), ..
		TDisplayInitCommand.Create($11, Null, 120), ..
		TDisplayInitCommand.Create($2C, [Byte($00), Byte($00), Byte($00), Byte($00)])]
End Function
?
