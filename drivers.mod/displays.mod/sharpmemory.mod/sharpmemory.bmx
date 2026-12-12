' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: SHARP Memory LCDs using write-only SPI and serial VCOM inversion.
about: Use a mode 0, 8-bit MSB-first SPI controller and an active-high chip
select. Presentations service VCOM when due. Call ServiceVCOM regularly
while the powered panel is idle.
End Rem
Module Embedded.Drivers.Displays.SharpMemory
?embedded

Import BRL.Blitz
Import Embedded.Drivers.Display
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.SPI
Import Embedded.System.Time
?esp32
Import "native/esp32_dma.c"
Private
Extern "C"
	Function DMAOpen:Byte Ptr(controller:Int, clock:Int, tx:Int, cs:Int, hz:Int, maximum:Int, rowBytes:Int, height:Int) = "sharp_dma_open"
	Function DMAWait:Int(bus:Byte Ptr) = "sharp_dma_wait"
	Function DMASubmit:Int(bus:Byte Ptr, pixels:Byte Ptr, stride:Int, first:Int, rows:Int, mask:Byte Ptr, compare:Int, command:Int, due:Int) = "sharp_dma_submit"
	Function DMAClose:Int(bus:Byte Ptr) = "sharp_dma_close"
End Extern
Public
?embedded

Rem
bbdoc: Geometry and bus settings for a serial-VCOM SHARP Memory LCD.
End Rem
Type TSharpMemoryConfig
	Field width:Int
	Field height:Int
	Field orientation:Int
	Field recommendedBusHz:UInt
	Field maximumBusHz:UInt

	Rem
	bbdoc: Creates the configuration for the Adafruit 2.7-inch 400x240 breakout (4694).
	End Rem
	Function Adafruit400x240:TSharpMemoryConfig()
		Local config:TSharpMemoryConfig = New TSharpMemoryConfig
		config.width = 400
		config.height = 240
		config.recommendedBusHz = 1000000
		config.maximumBusHz = 2000000
		Return config
	End Function
End Type

Rem
bbdoc: A SHARP Memory LCD with one-byte row addresses and Mono1 pixels.
End Rem
Type TSharpMemoryDisplay Extends TDisplay
	Private
	' The wire protocol sends the low command bits first. These masks are
	' already reversed to match the SPI order of the Mono1 framebuffer.
	Const WriteRows:Int = $80
	Const VCOMHigh:Int = $40
	Const ClearMemory:Int = $20
	Const VCOMInterval:ULong = 500
	Const TransferBytes:Int = 1024

	Field controller:Int
	Field chipSelectPin:UInt
	Field displayWidth:Int
	Field displayHeight:Int
	Field rowBytes:Int
	Field maximumBusHz:UInt
	Field transferBuffer:Byte[]
	Field dirtyRows:Byte[32]
	Field initialized:Int
	Field vcom:Int
	Field lastVCOM:ULong

?esp32
	Field dma:Byte Ptr
	Field dmaClosed:Int
	Field queuedVCOM:Int
	Field lastWireBytes:Int
?embedded

	Public
	Rem
	bbdoc: Creates a display using a caller-initialized SPI controller and an active-high CS GPIO.
	returns: A display description or Null for invalid settings.
	End Rem
	Function Create:TSharpMemoryDisplay(controller:Int, chipSelectPin:UInt, config:TSharpMemoryConfig)
		If controller < 0 Or controller >= SPIControllerCount() Or Not config Or ..
				config.width <= 0 Or config.width Mod 8 Or config.width / 8 > TransferBytes - 4 Or ..
				config.height <= 0 Or config.height > 255 Or Not config.maximumBusHz Or ..
				Not GPIOIsValid(chipSelectPin) Or Not GPIOIsOutputCapable(chipSelectPin) Then Return Null
		Local display:TSharpMemoryDisplay = New TSharpMemoryDisplay
		display.controller = controller
		display.chipSelectPin = chipSelectPin
		display.displayWidth = config.width
		display.displayHeight = config.height
		display.rowBytes = config.width / 8
		display.maximumBusHz = config.maximumBusHz
		display.transferBuffer = New Byte[TransferBytes]
		If Not display.SetOrientation(config.orientation) Then Return Null
		Return display
	End Function

?esp32
	Rem
	bbdoc: Opens and clears a Sharp panel on a dedicated, idle ESP32 SPI controller.
	about: Pass physical output pins. This connection owns the bus until CloseDMA().
	It allocates a full Mono1 comparison image and one whole-panel DMA packet.
	Use one rendering task. Ordinary Present methods are synchronous.
	End Rem
	Function OpenDMA:TSharpMemoryDisplay(controller:Int, clockPin:Int, transmitPin:Int, chipSelectPin:UInt, config:TSharpMemoryConfig, hz:Int)
		Local display:TSharpMemoryDisplay = Create(controller, chipSelectPin, config)
		If Not display Then Return Null
		display.dma = DMAOpen(controller, clockPin, transmitPin, Int(chipSelectPin), hz, Int(config.maximumBusHz), display.rowBytes, display.displayHeight)
		If Not display.dma Then Return Null
		If Not display.Initialize() Then
			display.CloseDMA()
			Return Null
		End If
		Return display
	End Function

	Rem
	bbdoc: Queues complete physical rows that differ from the last presentation.
	about: Requires OpenDMA(). The first submission sends every row. This waits for
	any previous transfer before packing into driver-owned storage. The caller can
	immediately redraw the same source on return. An identical frame only sends
	a VCOM command when due. On failure retry with the complete desired image.
	returns: True on submission or a negative DisplayError value.
	End Rem
	Method BeginChangedFrame:Int(frame:TDisplayBuffer)
		If Not initialized Or Not dma Then Return DisplayErrorInvalidArgument
		If Not frame Or frame.Width() < displayWidth Or frame.Height() < displayHeight Or ..
				Not frame.Pixels() Or frame.Stride() < rowBytes Then Return DisplayErrorInvalidArgument
		If frame.Format() <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		If Not FinishDMA() Then Return DisplayErrorGeneric
		queuedVCOM = PendingVCOM()
		lastWireBytes = DMASubmit(dma, frame.Pixels(), frame.Stride(), 0, displayHeight, Null, True, WriteRows | queuedVCOM, queuedVCOM <> vcom)
		If lastWireBytes < 0 Then
			queuedVCOM = vcom
			Return DisplayErrorGeneric
		End If
		Return True
	End Method

	Rem
	bbdoc: Returns the last changed-frame submission size in wire bytes, zero for an idle frame, or -1 on submission failure.
	End Rem
	Method ChangedFrameWireBytes:Int()
		Return lastWireBytes
	End Method

	Rem
	bbdoc: Waits for panel transmission and commits any queued VCOM inversion.
	End Rem
	Method FinishDMA:Int()
		If Not dma Then Return False
		If Not DMAWait(dma) Then Return False
		CommitVCOM(queuedVCOM)
		Return True
	End Method

	Rem
	bbdoc: Drains the transfer, releases the SPI controller and frees native storage.
	about: Call before discarding a DMA display. A powered idle panel still needs VCOM service.
	End Rem
	Method CloseDMA:Int()
		If Not dma Then Return dmaClosed
		If Not FinishDMA() Or Not DMAClose(dma) Then Return False
		dma = Null
		dmaClosed = True
		initialized = False
		Return True
	End Method
?embedded

	Method Width:Int() Override
		Return displayWidth
	End Method

	Method Height:Int() Override
		Return displayHeight
	End Method

	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatMono1
	End Method

	Rem
	bbdoc: Configures SPI framing and clears the panel memory to white.
	returns: True on success.
	End Rem
	Method Initialize:Int()
		initialized = False
?esp32
		If dmaClosed Then Return False
		If dma Then
			If Not FinishDMA() Then Return False
			initialized = SendCommand(ClearMemory, PendingVCOM())
			Return initialized
		End If
?embedded
		Local busHz:UInt = SPIGetBaudrate(controller)
		If Not busHz Or busHz > maximumBusHz Then Return False
		If Not GPIOInit(chipSelectPin) Or Not GPIOSetOutput(chipSelectPin) Then Return False
		GPIOPut(chipSelectPin, False)
		If Not SPISetFormat(controller, 8, SPIClockPolarity0, SPIClockPhase0, SPIBitOrderMSBFirst) Then Return False
		vcom = 0
		lastVCOM = MonotonicMilliseconds()
		initialized = SendCommand(ClearMemory, vcom)
		Return initialized
	End Method

	Rem
	bbdoc: Serial output enable is unsupported on this connection.
	about: The breakout keeps DISP high by default.
	End Rem
	Method SetEnabled:Int(enabled:Int) Override
		Return False
	End Method

	Rem
	bbdoc: Maintains the panel's common-voltage inversion without changing pixels.
	about: Call at least every 100 ms when presentations are idle. Calls before
	the next VCOM change is due return without transmitting.
	returns: True on success or when no change is due.
	End Rem
	Method ServiceVCOM:Int()
		If Not initialized Then Return False
?esp32
		If dma And Not FinishDMA() Then Return False
?embedded
		Local nextVCOM:Int = PendingVCOM()
		If nextVCOM = vcom Then Return True
		Return SendCommand(0, nextVCOM)
	End Method

	Rem
	bbdoc: Presents complete rows intersecting a clipped rectangle from a full Mono1 raster.
	returns: True on success or a DisplayError value.
	End Rem
	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If Not initialized Or Not pixels Or stride < rowBytes Or width <= 0 Or height <= 0 Then Return DisplayErrorInvalidArgument
		If format <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		Local firstRow:Int = Max(0, y)
		Local endRow:Int = Int(Min(Long(displayHeight), Long(y) + height))
		If x >= displayWidth Or Long(x) + width <= 0 Or endRow <= firstRow Then Return DisplayErrorInvalidArgument

		Return PresentRows(pixels + Long(firstRow) * stride, stride, firstRow, endRow - firstRow)
	End Method

	Method Capabilities:Int() Override
		Return DisplayCapabilityPartialPresent | DisplayCapabilityLocalPresent
	End Method

	Method LocalRequiresFullRows:Int() Override
		Return True
	End Method

	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, x:Int, y:Int, width:Int, height:Int) Override
		If format <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		If x <> 0 Or width <> displayWidth Then Return DisplayErrorInvalidArgument
		Return PresentRows(pixels, stride, y, height)
	End Method

	Rem
	bbdoc: Sends complete Mono1 rows from a row-local source, synchronously.
	about: The first source row maps to firstRow. Each source row must contain
	the full physical display width. Stride is in bytes.
	End Rem
	Method PresentRows:Int(pixels:Byte Ptr, stride:Int, firstRow:Int, rows:Int)
		If Not initialized Or Not pixels Or stride < rowBytes Or firstRow < 0 Or rows <= 0 Or ..
				firstRow > displayHeight - rows Then Return DisplayErrorInvalidArgument
		Return SendRows(pixels, stride, firstRow, rows, False)
	End Method

	Rem
	bbdoc: Sends the union of the affected physical rows in one panel transaction.
	about: Disjoint row runs retain their individual addresses. All regions use
	the same full-frame source. Scratch storage is fixed and reused on retry.
	End Rem
	Method PresentRegions:Int(buffer:TDisplayBuffer, x:Int Ptr, y:Int Ptr, width:Int Ptr, height:Int Ptr, count:Int) Override
		If Not initialized Or Not buffer Or buffer.Width() < displayWidth Or buffer.Height() < displayHeight Or ..
				Not x Or Not y Or Not width Or Not height Or count <= 0 Then Return DisplayErrorInvalidArgument
		If count = 1 Then Return PresentRegion(buffer, x[0], y[0], width[0], height[0])
		If buffer.Format() <> DisplayPixelFormatMono1 Then Return DisplayErrorUnsupportedFormat
		If Not buffer.Pixels() Or buffer.Stride() < rowBytes Then Return DisplayErrorInvalidArgument
		MemClear(Varptr dirtyRows[0], 32)
		Local firstRow:Int = displayHeight, endRow:Int
		For Local i:Int = 0 Until count
			Local top:Int = Max(0, y[i])
			Local bottom:Int = Int(Min(Long(displayHeight), Long(y[i]) + height[i]))
			If width[i] <= 0 Or height[i] <= 0 Or x[i] >= displayWidth Or ..
					Long(x[i]) + width[i] <= 0 Or top >= bottom Then Return DisplayErrorInvalidArgument
			firstRow = Min(top, firstRow)
			endRow = Max(bottom, endRow)
			For Local row:Int = top Until bottom
				dirtyRows[row Shr 3] :| Byte(1 Shl (row & 7))
			Next
		Next
		Return SendRows(buffer.Pixels() + Long(firstRow) * buffer.Stride(), buffer.Stride(), firstRow, endRow - firstRow, True)
	End Method

	Private
	Method SendRows:Int(pixels:Byte Ptr, stride:Int, firstRow:Int, rows:Int, selected:Int)
?esp32
		If dma Then
			If Not FinishDMA() Then Return DisplayErrorGeneric
			Local mask:Byte Ptr
			If selected Then mask = Varptr dirtyRows[0]
			queuedVCOM = PendingVCOM()
			If DMASubmit(dma, pixels, stride, firstRow, rows, mask, False, WriteRows | queuedVCOM, False) < 0 Then
				queuedVCOM = vcom
				Return DisplayErrorGeneric
			End If
			If Not FinishDMA() Then Return DisplayErrorGeneric
			Return True
		End If
?embedded
		Local nextVCOM:Int = PendingVCOM()
		Local packet:Byte Ptr = Varptr transferBuffer[0]
		packet[0] = Byte(WriteRows | nextVCOM)
		Local count:Int = 1
		Local success:Int = True
		BeginTransfer()
		For Local row:Int = firstRow Until firstRow + rows
			If selected And Not (dirtyRows[row Shr 3] & (1 Shl (row & 7))) Then Continue
			' Leave room for the final zero byte after the last row.
			If count + rowBytes + 3 > transferBuffer.length Then
				success = SPIWriteBlocking(controller, packet, count) = count
				If Not success Then Exit
				count = 0
			End If
			packet[count] = ReverseByte(row + 1)
			count :+ 1
			MemCopy(packet + count, pixels + Long(row - firstRow) * stride, Size_T(rowBytes))
			count :+ rowBytes
			packet[count] = 0
			count :+ 1
		Next
		If success Then
			packet[count] = 0
			count :+ 1
			success = SPIWriteBlocking(controller, packet, count) = count
		End If
		EndTransfer()
		If Not success Then Return DisplayErrorGeneric
		CommitVCOM(nextVCOM)
		Return True
	End Method

	Private
	Method PendingVCOM:Int()
		If MonotonicMilliseconds() - lastVCOM >= VCOMInterval Then Return vcom ~ VCOMHigh
		Return vcom
	End Method

	Method CommitVCOM(nextVCOM:Int)
		If nextVCOM = vcom Then Return
		vcom = nextVCOM
		lastVCOM = MonotonicMilliseconds()
	End Method

	Method BeginTransfer()
		GPIOPut(chipSelectPin, True)
		SleepMicroseconds(3)
	End Method

	Method EndTransfer()
		SleepMicroseconds(1)
		GPIOPut(chipSelectPin, False)
		SleepMicroseconds(1)
	End Method

	Method SendCommand:Int(command:Int, nextVCOM:Int)
?esp32
		If dma Then
			If DMASubmit(dma, Null, 0, 0, 0, Null, False, command | nextVCOM, True) < 0 Then Return False
			queuedVCOM = nextVCOM
			Return FinishDMA()
		End If
?embedded
		Local packet:Byte[2]
		packet[0] = Byte(command | nextVCOM)
		packet[1] = 0
		BeginTransfer()
		Local success:Int = SPIWriteBlocking(controller, Varptr packet[0], 2) = 2
		EndTransfer()
		If success Then CommitVCOM(nextVCOM)
		Return success
	End Method

	Function ReverseByte:Byte(value:Int)
		value = ((value & $55) Shl 1) | ((value Shr 1) & $55)
		value = ((value & $33) Shl 2) | ((value Shr 2) & $33)
		Return Byte((value Shl 4) | (value Shr 4))
	End Function
End Type
?
