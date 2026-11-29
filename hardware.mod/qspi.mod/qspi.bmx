' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Portable quad-SPI command and data transport for embedded peripherals.
about: Eight-bit command and 24-bit address phases use one data line. Payloads
can use one or four lines. Transactions complete before returning.
End Rem
Module Embedded.Hardware.QSPI
?esp32
Import "native/esp32_qspi.c"
?pico
Import "native/pico_qspi.c"
?embedded

Rem
bbdoc: A synchronous quad-SPI peripheral connection.
End Rem
Type TQSPIBus Abstract
	Method SupportsQueuedQuad:Int()
		Return False
	End Method

	Rem
	bbdoc: Starts a single quad write. Keep the source unchanged until FinishWrite returns.
	about: On success the bus retains the managed array. Close drains an outstanding write.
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
	Function _QSPICreate:Byte Ptr(controller:Int, clockPin:Int, io0:Int, io1:Int, io2:Int, io3:Int, chipSelect:Int, frequency:UInt) = "bmx_embedded_qspi_create"
	Function _QSPIWrite:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int, quad:Int) = "bmx_embedded_qspi_write"
	Function _QSPIRead:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int, dummyClocks:Int) = "bmx_embedded_qspi_read"
	Function _QSPIClose(handle:Byte Ptr) = "bmx_embedded_qspi_close"
End Extern

?pico
Extern "C"
	Function _QSPIBeginQuad:Int(handle:Byte Ptr, opcode:UInt, address:UInt, data:Byte Ptr, length:Int) = "bmx_embedded_qspi_begin_quad"
	Function _QSPIFinish:Int(handle:Byte Ptr) = "bmx_embedded_qspi_finish"
End Extern
?esp32 Or pico
Type TNativeQSPIBus Extends TQSPIBus
?pico
	Field pending:Byte[]

	Method SupportsQueuedQuad:Int() Override
		Return handle <> Null
	End Method

	Method BeginQuadWrite:Int(opcode:Byte, address:UInt, data:Byte[], length:Int) Override
		If pending Or length <= 0 Or length > data.Length Then Return False
		pending = data
		If _QSPIBeginQuad(handle, UInt(opcode) & $ff, address, Varptr data[0], length) Then Return True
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
?pico
		pending = Null
?esp32 Or pico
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
param: The requested clock in hertz.
returns: A bus connection, or Null if unavailable or configuration fails.
about: On ESP32 the connection claims the selected SPI controller until Close.
On Pico it claims a PIO state machine and DMA channel; IO0-IO3 must be
consecutive GPIOs in ascending order.
End Rem
Function QSPIOpen:TQSPIBus(controller:Int, clockPin:Int, io0:Int, io1:Int, io2:Int, io3:Int, chipSelect:Int, frequency:UInt)
?esp32 Or pico
	Local handle:Byte Ptr = _QSPICreate(controller, clockPin, io0, io1, io2, io3, chipSelect, frequency)
	If Not handle Then Return Null
	Local bus:TNativeQSPIBus = New TNativeQSPIBus
	bus.handle = handle
	Return bus
?embedded And Not esp32 And Not pico
	Return Null
?embedded
End Function
?
