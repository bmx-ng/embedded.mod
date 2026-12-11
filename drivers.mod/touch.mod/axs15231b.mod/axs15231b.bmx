' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Polled single-contact AXS15231B capacitive touch over portable I2C.
about: The application configures the bus and any board-specific power and
reset signals. PollContacts reads a snapshot; StartEvents integrates with PollSystem.
End Rem
Module Embedded.Drivers.Touch.AXS15231B
?embedded

Import Embedded.Drivers.Touch
Import Embedded.Hardware.I2C

Const AXS15231BTouchAddress:UInt = $3b

Rem
bbdoc: The I2C touch interface of an AXS15231B touchscreen.
End Rem
Type TAXS15231BTouch Extends TTouchDevice
	Private
	Const TransferTimeoutUs:UInt = 20000

	Field controller:Int
	Field address:UInt
	Field panelWidth:Int
	Field panelHeight:Int
	Field initialized:Int
	Field active:Int
	Field contactXPosition:Int
	Field contactYPosition:Int
	Field report:Byte[8]

	Public
	Rem
	bbdoc: Creates a touch device for a configured I2C bus and native display geometry.
	End Rem
	Function Create:TAXS15231BTouch(controller:Int, width:Int, height:Int, address:UInt = AXS15231BTouchAddress)
		If controller < 0 Or controller >= I2CControllerCount() Or address < $08 Or address > $77 Or ..
				width <= 0 Or width > 4096 Or height <= 0 Or height > 4096 Then Return Null
		Local device:TAXS15231BTouch = New TAXS15231BTouch
		device.controller = controller
		device.address = address
		device.panelWidth = width
		device.panelHeight = height
		Return device
	End Function

	Rem
	bbdoc: Checks that the controller responds to a contact report request.
	End Rem
	Method Initialize:Int()
		If initialized Then Return True
		initialized = ReadReport() >= 0
		Return initialized
	End Method

	Method Width:Int() Override
		Return panelWidth
	End Method

	Method Height:Int() Override
		Return panelHeight
	End Method

	Method PollContacts:Int() Override
		If Not initialized Then Return -1
		Return ReadReport()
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
	bbdoc: Stops polling events and invalidates the contact snapshot.
	End Rem
	Method Close()
		StopEvents()
		initialized = False
		active = False
	End Method

	Private
	Method ReadReport:Int()
		' The touch protocol uses a command write with STOP, then a separate read.
		' See Espressif's touch_axs15231b_read_data in esp_lcd_axs15231b.c.
		Local command:Byte[11]
		command[0] = $b5
		command[1] = $ab
		command[2] = $a5
		command[3] = $5a
		command[7] = 8
		If I2CWriteTimeout(controller, address, Varptr command[0], command.length, TransferTimeoutUs) <> command.length Or ..
				I2CReadTimeout(controller, address, Varptr report[0], report.length, TransferTimeoutUs) <> report.length Then Return -1
		active = report[1] = 1
		If active Then
			contactXPosition = Min(panelWidth - 1, (Int(report[2] & $0f) Shl 8) | Int(report[3]))
			contactYPosition = Min(panelHeight - 1, (Int(report[4] & $0f) Shl 8) | Int(report[5]))
		End If
		Return active
	End Method
End Type
?
