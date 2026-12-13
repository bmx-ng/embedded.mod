' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: SSD1683 monochrome e-paper over portable SPI.
about: By default each presentation refreshes the panel and enters deep sleep.
Enable partial updates to retain a reference image between presentations.
End Rem
Module Embedded.Drivers.Displays.SSD1683
?embedded

Import Embedded.Drivers.Displays.SSD168x

Type TSSD1683Config Extends TSSD168xConfig
	Rem
	bbdoc: WeAct Studio 4.2-inch E042A87, black and white, 400x300.
	End Rem
	Function WeAct42BW:TSSD1683Config()
		Local config:TSSD1683Config = New TSSD1683Config
		config.width = 400
		config.height = 300
		config.recommendedBusHz = 2000000
		' WeAct's solid-fill example counts down from row 299. Start at row 0
		' and increment both axes to keep top-down text upright.
		config.initialization = [..
			TDisplayInitCommand.Create($01, [Byte($2b), Byte($01), Byte($00)]), ..
			TDisplayInitCommand.Create($11, [Byte($03)]), ..
			TDisplayInitCommand.Create($3c, [Byte($01)]), ..
			TDisplayInitCommand.Create($21, [Byte($40)])]
		Return config
	End Function
End Type

Type TSSD1683Display Extends TSSD168xDisplay
	Rem
	bbdoc: Describes a display on a configured SPI bus.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Active-high BUSY input GPIO.
	param: Panel configuration. Width must be a multiple of eight pixels.
	returns: The display or Null for invalid settings.
	End Rem
	Function Create:TSSD1683Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TSSD1683Config)
		If Not config Or config.columnOffset Or config.width > 400 Or config.height > 300 Or (config.width & 7) Then Return Null
		Local display:TSSD1683Display = New TSSD1683Display
		If Not Configure(display, controller, chipSelectPin, dataCommandPin, resetPin, busyPin, config) Then Return Null
		Return display
	End Function
End Type
?
