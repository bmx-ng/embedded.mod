' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Steady PWM brightness through an SN3193 LED backlight controller.
about: The application configures the portable I2C bus first. A backlight
instance selects one output. The Waveshare LCD1602 uses output 1.
End Rem
Module Embedded.Drivers.Backlight.SN3193
?embedded

Import Embedded.Hardware.I2C

Const SN3193DefaultAddress:UInt = $6b

Type TSN3193Backlight
	Private
	Field controller:Int
	Field address:UInt
	Field channel:Int
	Field initialized:Int
	Field transfer:Byte[2]

	Public
	Rem
	bbdoc: Describes an SN3193 backlight on an initialized I2C bus.
	param: I2C controller index.
	param: Output number from 1 through 3.
	param: Seven-bit I2C address.
	returns: The device description, or Null for invalid settings.
	End Rem
	Function Create:TSN3193Backlight(controller:Int, channel:Int = 1, address:UInt = SN3193DefaultAddress)
		If controller < 0 Or controller >= I2CControllerCount() Or channel < 1 Or channel > 3 Or ..
				address < $08 Or address > $77 Then Return Null
		Local backlight:TSN3193Backlight = New TSN3193Backlight
		backlight.controller = controller
		backlight.address = address
		backlight.channel = channel
		Return backlight
	End Function

	Rem
	bbdoc: Selects steady PWM mode at the given brightness.
	param: Initial brightness from 0 through 100.
	returns: True when setup and duty-cycle writes succeed.
	End Rem
	Method Initialize:Int(percent:Int = 100)
		If percent < 0 Or percent > 100 Then Return False
		initialized = False
		' Steady mode and current setting used by the Waveshare LCD1602.
		If Not WriteRegister($00, $20) Or Not WriteRegister($02, $00) Or ..
				Not WriteRegister($03, $00) Or Not WriteRegister($1d, Byte(1 Shl (channel - 1))) Then Return False
		initialized = ApplyBrightness(percent)
		Return initialized
	End Method

	Rem
	bbdoc: Sets the backlight PWM duty cycle.
	param: Brightness from 0 (off) to 100 (full).
	returns: True when both the write and latch succeed.
	End Rem
	Method SetBrightness:Int(percent:Int)
		If Not initialized Or percent < 0 Or percent > 100 Then Return False
		Return ApplyBrightness(percent)
	End Method

	Private
	Method ApplyBrightness:Int(percent:Int)
		Local duty:Byte = Byte((percent * 255 + 50) / 100)
		Return WriteRegister(Byte($03 + channel), duty) And WriteRegister($07, $00)
	End Method

	Method WriteRegister:Int(register:Byte, value:Byte)
		transfer[0] = register
		transfer[1] = value
		Return I2CWriteTimeout(controller, address, Varptr transfer[0], 2, 20000) = 2
	End Method
End Type
?
