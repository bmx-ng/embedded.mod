' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: JD79667-family four-colour e-paper over portable SPI.
about: Presentation converts RGB565 to black, white, yellow or red and
performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.JD79667
?embedded

Import Embedded.Drivers.Displays.JD7966x

Type TJD79667Config Extends TJD7966xConfig
	Rem
	bbdoc: WeAct Studio 2.9-inch GDEY029F51H, black, white, yellow and red.
	End Rem
	Function WeAct29FourColour:TJD79667Config()
		Local config:TJD79667Config = New TJD79667Config
		config.width = 168
		config.height = 384
		config.orientation = DisplayOrientation90
		config.recommendedBusHz = 2000000
		' GDEY029F51H register settings, including 168 sources and 384 gates.
		config.initialization = [..
			TDisplayInitCommand.Create($4d, [Byte($78)]), ..
			TDisplayInitCommand.Create($00, [Byte($0f), Byte($29)]), ..
			TDisplayInitCommand.Create($01, [Byte($07), Byte($00)]), ..
			TDisplayInitCommand.Create($03, [Byte($10), Byte($54), Byte($44)]), ..
			TDisplayInitCommand.Create($06, [Byte($05), Byte($00), Byte($3f), Byte($0a), Byte($25), Byte($12), Byte($1a)]), ..
			TDisplayInitCommand.Create($50, [Byte($37)]), ..
			TDisplayInitCommand.Create($60, [Byte($02), Byte($02)]), ..
			TDisplayInitCommand.Create($61, [Byte($00), Byte($a8), Byte($01), Byte($80)]), ..
			TDisplayInitCommand.Create($e7, [Byte($1c)]), ..
			TDisplayInitCommand.Create($e3, [Byte($22)]), ..
			TDisplayInitCommand.Create($b4, [Byte($d0)]), ..
			TDisplayInitCommand.Create($b5, [Byte($03)]), ..
			TDisplayInitCommand.Create($e9, [Byte($01)]), ..
			TDisplayInitCommand.Create($30, [Byte($08)])]
		Return config
	End Function
End Type

Type TJD79667Display Extends TJD7966xDisplay
	Rem
	bbdoc: Describes a display on a configured SPI bus.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Active-low BUSY input GPIO.
	param: Panel configuration. Width must be a multiple of four pixels.
	returns: The display or Null for invalid settings.
	End Rem
	Function Create:TJD79667Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TJD79667Config)
		Local display:TJD79667Display = New TJD79667Display
		If Not Configure(display, controller, chipSelectPin, dataCommandPin, resetPin, busyPin, config, True) Then Return Null
		Return display
	End Function
End Type
?
