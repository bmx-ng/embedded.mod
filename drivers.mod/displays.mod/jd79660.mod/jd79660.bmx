' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: JD79660-family four-colour e-paper over portable SPI.
about: Presentation converts RGB565 to black, white, yellow or red and
performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.JD79660
?embedded

Import Embedded.Drivers.Displays.JD7966x

Type TJD79660Config Extends TJD7966xConfig
	Rem
	bbdoc: Waveshare 1.54-inch e-Paper Module (G), V1, 200x200.
	End Rem
	Function Waveshare154G:TJD79660Config()
		Local config:TJD79660Config = New TJD79660Config
		config.width = 200
		config.height = 200
		config.recommendedBusHz = 2000000
		' Panel register values from the Waveshare V1 reference, EPD_1in54g.
		config.initialization = [..
			TDisplayInitCommand.Create($4d, [Byte($78)]), ..
			TDisplayInitCommand.Create($00, [Byte($0f), Byte($29)]), ..
			TDisplayInitCommand.Create($06, [Byte($0d), Byte($12), Byte($30), Byte($20), Byte($19), Byte($2a), Byte($22)]), ..
			TDisplayInitCommand.Create($50, [Byte($37)]), ..
			TDisplayInitCommand.Create($61, [Byte($00), Byte($c8), Byte($00), Byte($c8)]), ..
			TDisplayInitCommand.Create($e9, [Byte($01)]), ..
			TDisplayInitCommand.Create($30, [Byte($08)])]
		Return config
	End Function
End Type

Type TJD79660Display Extends TJD7966xDisplay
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
	Function Create:TJD79660Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TJD79660Config)
		Local display:TJD79660Display = New TJD79660Display
		If Not Configure(display, controller, chipSelectPin, dataCommandPin, resetPin, busyPin, config, False) Then Return Null
		Return display
	End Function
End Type
?
