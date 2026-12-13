' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: JD79661-family four-colour e-paper over portable SPI.
about: Presentation converts RGB565 to black, white, yellow or red and
performs a synchronous full refresh. The panel enters deep sleep after
each successful refresh and retains the image.
End Rem
Module Embedded.Drivers.Displays.JD79661
?embedded

Import Embedded.Drivers.Displays.JD7966x

Type TJD79661Config Extends TJD7966xConfig
	Rem
	bbdoc: Waveshare 2.9-inch e-Paper Module (G), black, white, yellow and red.
	End Rem
	Function Waveshare29G:TJD79661Config()
		Local config:TJD79661Config = New TJD79661Config
		config.width = 128
		config.height = 296
		config.orientation = DisplayOrientation90
		config.recommendedBusHz = 2000000
		config.waitAfterReset = True
		config.powerOnDelayMs = 500
		' Waveshare EPD_2IN9G_Init, normal four-colour refresh.
		config.initialization = [..
			TDisplayInitCommand.Create($4d, [Byte($78)]), ..
			TDisplayInitCommand.Create($00, [Byte($0f), Byte($29)]), ..
			TDisplayInitCommand.Create($01, [Byte($07), Byte($00)]), ..
			TDisplayInitCommand.Create($03, [Byte($10), Byte($54), Byte($44)]), ..
			TDisplayInitCommand.Create($06, [Byte($0f), Byte($0a), Byte($2f), Byte($25), Byte($22), Byte($2e), Byte($21)]), ..
			TDisplayInitCommand.Create($41, [Byte($00)]), ..
			TDisplayInitCommand.Create($50, [Byte($37)]), ..
			TDisplayInitCommand.Create($60, [Byte($02), Byte($02)]), ..
			TDisplayInitCommand.Create($61, [Byte($00), Byte($80), Byte($01), Byte($28)]), ..
			TDisplayInitCommand.Create($65, [Byte($00), Byte($00), Byte($00), Byte($00)]), ..
			TDisplayInitCommand.Create($e7, [Byte($1c)]), ..
			TDisplayInitCommand.Create($e3, [Byte($22)]), ..
			TDisplayInitCommand.Create($b4, [Byte($d0)]), ..
			TDisplayInitCommand.Create($b5, [Byte($03)]), ..
			TDisplayInitCommand.Create($e9, [Byte($01)]), ..
			TDisplayInitCommand.Create($30, [Byte($08)])]
		Return config
	End Function
End Type

Type TJD79661Display Extends TJD7966xDisplay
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
	Function Create:TJD79661Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TJD79661Config)
		Local display:TJD79661Display = New TJD79661Display
		If Not Configure(display, controller, chipSelectPin, dataCommandPin, resetPin, busyPin, config, False) Then Return Null
		Return display
	End Function
End Type
?
