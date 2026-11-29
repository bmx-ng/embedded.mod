' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Portable quad-SPI command and data transport for embedded peripherals.
about: Eight-bit command and 24-bit address phases use one data line. Payloads
can use one or four lines. Write and Read complete before returning. BeginQuadWrite supports one pending DMA transfer.
End Rem
Module Embedded.Hardware.QSPI
?esp32
Import "native/esp32_qspi.c"
?pico
Import "native/pico_qspi.c"
?embedded

Rem
bbdoc: A quad-SPI peripheral connection with optional queued writes.
End Rem
Type TQSPIBus Abstract
	Method MaxTransferBytes:Int()
		Return 4092
	End Method

	Rem
	bbdoc: True when the bus can transmit quad payloads directly from DMA-accessible memory.
	End Rem
	Method SupportsDirectQuad:Int()
		Return False
	End Method

	Rem
	bbdoc: Synchronously sends a quad payload from suitably aligned DMA memory without a bounce buffer.
	returns: True when the write completes. Invalid or inaccessible storage fails the transfer.
	End Rem
	Method WriteDirectQuad:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int)
		Return False
	End Method

	Rem
	bbdoc: Queues a slice of a managed DMA-accessible array, retaining it through FinishWrite.
	End Rem
	Method BeginQuadWriteRange:Int(opcode:Byte, address:UInt, data:Byte[], offset:Int, length:Int)
		If offset <> 0 Then Return False
		Return BeginQuadWrite(opcode, address, data, length)
	End Method

	Method SupportsQueuedQuad:Int()
		Return False
	End Method

	Rem
	bbdoc: Starts a single quad write. Keep the source unchanged until FinishWrite returns.
	about: On success the bus retains the managed array. ESP32 requires DMA-accessible
	aligned source storage for queued writes. An unsuitable array fails at submission.
	Close drains an outstanding write.
	End Rem
	Method BeginQuadWrite:Int(opcode:Byte, address:UInt, data:Byte[], length:Int)
		Return False
	End Method

	Method FinishWrite:Int()
		Return False
	End Method

	Rem
	bbdoc: Writes a command, address and optional payload.
	param: Eight-bit command opcode.
	param: Twenty-four-bit address.
	param: Pointer to the payload, or Null for a command without data.
	param: Payload length in bytes.
	param: True for four data lines, False for a single data line.
	returns: True on success.
	End Rem
	Method Write:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int, quad:Int) Abstract

	Rem
	bbdoc: Reads data after a command and address.
	param: Eight-bit command opcode.
	param: Twenty-four-bit address.
	param: Destination pointer.
	param: Number of bytes to read.
	param: Number of dummy clock cycles before receiving data.
	returns: True on success.
	End Rem
	Method Read:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int, dummyClocks:Int = 0) Abstract

	Rem
	bbdoc: Releases the peripheral connection and its hardware resources.
	End Rem
	Method Close() Abstract
End Type

?esp32 Or pico
Private
Extern "C"
?esp32
	Function _QSPIWriteDirect:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int) = "bmx_embedded_qspi_write_direct"
	Function _QSPICreate:Byte Ptr(controller:Int, clockPin:Int, io0:Int, io1:Int, io2:Int, io3:Int, chipSelect:Int, frequency:UInt, maxTransferBytes:Int, readFrequency:UInt) = "bmx_embedded_qspi_create"
?pico
	Function _QSPICreate:Byte Ptr(controller:Int, clockPin:Int, io0:Int, io1:Int, io2:Int, io3:Int, chipSelect:Int, frequency:UInt, readFrequency:UInt) = "bmx_embedded_qspi_create"
?esp32 Or pico
	Function _QSPIWrite:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int, quad:Int) = "bmx_embedded_qspi_write"
	Function _QSPIRead:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int, dummyClocks:Int) = "bmx_embedded_qspi_read"
	Function _QSPIClose(handle:Byte Ptr) = "bmx_embedded_qspi_close"

	Function _QSPIBeginQuad:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int) = "bmx_embedded_qspi_begin_quad"
	Function _QSPIFinish:Int(handle:Byte Ptr) = "bmx_embedded_qspi_finish"
End Extern
?esp32 Or pico
Type TNativeQSPIBus Extends TQSPIBus
	Field transferLimit:Int

	Method MaxTransferBytes:Int() Override
		Return transferLimit
	End Method
	Field pending:Byte[]

	Method SupportsDirectQuad:Int() Override
		Return handle <> Null
	End Method

	Method WriteDirectQuad:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int) Override
?esp32
		Return _QSPIWriteDirect(handle, UInt(opcode) & $ff, address, data, length)
?pico
		Return Write(opcode, address, data, length, True)
?esp32 Or pico
	End Method

	Method SupportsQueuedQuad:Int() Override
		Return handle <> Null
	End Method

	Method BeginQuadWrite:Int(opcode:Byte, address:UInt, data:Byte[], length:Int) Override
		Return BeginQuadWriteRange(opcode, address, data, 0, length)
	End Method

	Method BeginQuadWriteRange:Int(opcode:Byte, address:UInt, data:Byte[], offset:Int, length:Int) Override
		If pending Or offset < 0 Or length <= 0 Or length > data.Length - offset Then Return False
		pending = data
		If _QSPIBeginQuad(handle, UInt(opcode) & $ff, address, Varptr data[offset], length) Then Return True
		pending = Null
		Return False
	End Method

	Method FinishWrite:Int() Override
		If Not pending Then Return False
		Local result:Int = _QSPIFinish(handle)
		pending = Null
		Return result
	End Method
?esp32 Or pico
	Field handle:Byte Ptr

	Method Write:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int, quad:Int) Override
		Return _QSPIWrite(handle, UInt(opcode) & $ff, address, data, length, quad)
	End Method

	Method Read:Int(opcode:Byte, address:UInt, data:Byte Ptr, length:Int, dummyClocks:Int = 0) Override
		Return _QSPIRead(handle, UInt(opcode) & $ff, address, data, length, dummyClocks)
	End Method

	Method Close() Override
		If handle Then _QSPIClose(handle)
		handle = Null
		pending = Null
	End Method

	Method Delete()
		Close()
	End Method
End Type

Public
?
?embedded

Rem
bbdoc: Opens a quad-SPI device on a supported embedded target.
param: The general-purpose SPI controller index on ESP32, or PIO controller index on Pico.
param: The SPI clock GPIO.
param: The data line zero GPIO.
param: The data line one GPIO.
param: The data line two GPIO.
param: The data line three GPIO.
param: The active-low chip-select GPIO.
param: Requested write clock in hertz, including queued writes.
param: Maximum transaction size. ESP32 can reserve a larger DMA descriptor chain. Pico uses 4092 bytes.
param: Requested read clock in hertz for the complete read transaction. Zero or omitted uses the write clock.
returns: A bus connection, or Null if unavailable or configuration fails.
about: On ESP32 the connection claims the selected SPI controller until Close.
On Pico it claims a PIO state machine and DMA channel; IO0-IO3 must be
consecutive GPIOs in ascending order.
End Rem
Function QSPIOpen:TQSPIBus(controller:Int, clockPin:Int, io0:Int, io1:Int, io2:Int, io3:Int, chipSelect:Int, frequency:UInt, maxTransferBytes:Int = 4092, readFrequency:UInt = 0)
	If Not readFrequency Then readFrequency = frequency
?esp32
	Local handle:Byte Ptr = _QSPICreate(controller, clockPin, io0, io1, io2, io3, chipSelect, frequency, maxTransferBytes, readFrequency)
?pico
	If maxTransferBytes <> 4092 Then Return Null
	Local handle:Byte Ptr = _QSPICreate(controller, clockPin, io0, io1, io2, io3, chipSelect, frequency, readFrequency)
?esp32 Or pico
	If Not handle Then Return Null
	Local bus:TNativeQSPIBus = New TNativeQSPIBus
	bus.handle = handle
	bus.transferLimit = maxTransferBytes
	Return bus
?embedded And Not esp32 And Not pico
	Return Null
?embedded
End Function
?
