' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Portable single-contact CST816S and CST816T capacitive touch over I2C.
about: The application owns bus setup and GPIO selection. The active-low
interrupt signals a fresh report. Call PollContacts frequently or use
StartEvents with PollSystem.
End Rem
Module Embedded.Drivers.Touch.CST816
?embedded

Import Embedded.Drivers.Touch
Import Embedded.Hardware.GPIO
Import Embedded.Hardware.I2C
Import Embedded.System.Time

Const CST816DefaultAddress:UInt = $15
Const CST816SChipId:Int = $b4
Const CST816TChipId:Int = $b5

Private
Const TransferTimeoutUs:UInt = 20000
Public

Type TCST816Touch Extends TTouchDevice
	Private
	Field controller:Int
	Field address:UInt
	Field resetPin:UInt
	Field irqPin:UInt
	Field panelWidth:Int
	Field panelHeight:Int
	Field initialized:Int
	Field detectedChip:Int = -1
	Field firmware:Int = -1
	Field active:Int
	Field contactXPosition:Int
	Field contactYPosition:Int
	Field report:Byte[5]

	Public
	Rem
	bbdoc: Describes a touch controller connected to an initialized I2C bus.
	param: I2C controller index.
	param: Active-low reset GPIO.
	param: Active-low interrupt GPIO.
	param: Native touch width in display pixels.
	param: Native touch height in display pixels.
	param: Seven-bit I2C address.
	returns: The touch device, or Null for invalid settings.
	End Rem
	Function Create:TCST816Touch(controller:Int, resetPin:UInt, irqPin:UInt, ..
			width:Int, height:Int, address:UInt = CST816DefaultAddress)
		If controller < 0 Or controller >= I2CControllerCount() Or address < $08 Or address > $77 Or ..
				width <= 0 Or width > 4096 Or height <= 0 Or height > 4096 Or resetPin = irqPin Then Return Null
		If Not GPIOIsValid(resetPin) Or Not GPIOIsOutputCapable(resetPin) Or ..
				Not GPIOIsValid(irqPin) Or Not GPIOIsIRQCapable(irqPin) Then Return Null
		Local device:TCST816Touch = New TCST816Touch
		device.controller = controller
		device.address = address
		device.resetPin = resetPin
		device.irqPin = irqPin
		device.panelWidth = width
		device.panelHeight = height
		Return device
	End Function

	Rem
	bbdoc: Resets and identifies the controller and enables coordinate reports.
	returns: True when the chip is recognized and configured.
	End Rem
	Method Initialize:Int()
		If initialized Then Return True
		detectedChip = -1
		firmware = -1
		If Not GPIOInit(irqPin) Or Not GPIOSetInput(irqPin) Or Not GPIOPullUp(irqPin) Then Return False
		If Not GPIOInit(resetPin) Or Not GPIOSetOutput(resetPin) Or Not GPIOPut(resetPin, False) Then Return False
		SleepMilliseconds(100)
		If Not GPIOPut(resetPin, True) Then Return False
		SleepMilliseconds(20)

		' Some revisions only respond in a short window following reset.
		For Local attempt:Int = 0 Until 18
			detectedChip = ReadRegister($a7)
			If detectedChip = CST816SChipId Or detectedChip = CST816TChipId Then Exit
			SleepMilliseconds(10)
		Next
		If detectedChip <> CST816SChipId And detectedChip <> CST816TChipId Then Return False
		' Waveshare point mode supplies periodic reports while a finger is down.
		If Not WriteRegister($fe, $01) Then Return False ' Disable automatic sleep.
		If Not WriteRegister($ee, $01) Then Return False ' 10 ms normal scan interval.
		If Not WriteRegister($ed, $0f) Then Return False ' 1.5 ms IRQ pulse.
		If Not WriteRegister($fa, $41) Then Return False ' Coordinate interrupts.
		firmware = ReadRegister($a9)

		GPIOTakeIRQEvents(irqPin)
		initialized = GPIOSetIRQEnabled(irqPin, GPIOIRQEdgeFall, True)
		Return initialized
	End Method

	Rem
	bbdoc: Returns the identified controller ID, or -1 if it could not be read.
	End Rem
	Method ChipId:Int()
		Return detectedChip
	End Method

	Rem
	bbdoc: Returns the firmware revision, or -1 if it could not be read.
	End Rem
	Method FirmwareRevision:Int()
		Return firmware
	End Method

	Method Width:Int() Override
		Return panelWidth
	End Method

	Method Height:Int() Override
		Return panelHeight
	End Method

	Method PollContacts:Int() Override
		If Not initialized Then Return -1
		If Not GPIOTakeIRQEvents(irqPin) And GPIOGet(irqPin) Then Return active

		Local register:Byte = $02
		If I2CWriteReadTimeout(controller, address, Varptr register, 1, Varptr report[0], 5, TransferTimeoutUs) <> 5 Then Return -1
		Local eventCode:Int = report[1] Shr 6
		If eventCode = 1 Or (report[0] & $0f) = 0 Then
			active = False
		Else If eventCode <> 3 Then
			contactXPosition = Min(panelWidth - 1, (Int(report[1] & $0f) Shl 8) | report[2])
			contactYPosition = Min(panelHeight - 1, (Int(report[3] & $0f) Shl 8) | report[4])
			active = True
		End If
		Return active
	End Method

	Method ContactId:Int(index:Int) Override
		If active And index = 0 Then Return 0
		Return -1
	End Method

	Method ContactX:Int(index:Int) Override
		If active And index = 0 Then Return contactXPosition
		Return -1
	End Method

	Method ContactY:Int(index:Int) Override
		If active And index = 0 Then Return contactYPosition
		Return -1
	End Method

	Rem
	bbdoc: Stops contact events and disables this device's GPIO interrupt.
	End Rem
	Method Close()
		StopEvents()
		If initialized Then
			GPIOSetIRQEnabled(irqPin, GPIOIRQEdgeFall, False)
			GPIOTakeIRQEvents(irqPin)
		End If
		initialized = False
		active = False
	End Method

	Method Delete()
		Close()
	End Method

	Private
	Method ReadRegister:Int(register:Byte)
		Local value:Byte
		If I2CWriteReadTimeout(controller, address, Varptr register, 1, Varptr value, 1, TransferTimeoutUs) <> 1 Then Return -1
		Return Int(value)
	End Method

	Method WriteRegister:Int(register:Byte, value:Byte)
		Local data:Byte[2]
		data[0] = register
		data[1] = value
		Return I2CWriteTimeout(controller, address, Varptr data[0], 2, TransferTimeoutUs) = 2
	End Method
End Type
?
