' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: SSD1680 monochrome and three-colour e-paper over portable SPI.
about: By default each presentation refreshes the panel and enters deep sleep.
The WeAct presets use a 122x250 raster with landscape drawing coordinates.
End Rem
Module Embedded.Drivers.Displays.SSD1680
?embedded

Import Embedded.Drivers.Displays.SSD168x

Type TSSD1680Config Extends TSSD168xConfig
	Rem
	bbdoc: WeAct Studio 2.13-inch YRD0213BBS800F41HP-M7 black and white module.
	End Rem
	Function WeAct213BW:TSSD1680Config()
		Local config:TSSD1680Config = New TSSD1680Config
		config.width = 122
		config.height = 250
		config.columnOffset = 8 ' WeAct RAM X addresses $01 through $10, in bytes.
		config.orientation = DisplayOrientation270
		config.recommendedBusHz = 2000000
		config.partialBorder = $80
		config.partialMode = $ff
		config.seedBothBanks = True
		' 250 gates. Increment both addresses for top-down Mono1 storage.
		config.initialization = [..
			TDisplayInitCommand.Create($01, [Byte($f9), Byte(0), Byte(0)]), ..
			TDisplayInitCommand.Create($11, [Byte($03)]), ..
			TDisplayInitCommand.Create($3c, [Byte($05)]), ..
			TDisplayInitCommand.Create($21, [Byte(0), Byte(0)])]
		Return config
	End Function

	Rem
	bbdoc: WeAct Studio 2.13-inch E0213A179 black, white and red module.
	End Rem
	Function WeAct213BWR:TSSD1680Config()
		Local config:TSSD1680Config = New TSSD1680Config
		config.width = 122
		config.height = 250
		config.orientation = DisplayOrientation270
		config.recommendedBusHz = 2000000
		config.redPlane = True
		' The E0213A179 has 250 gates. WeAct's sample uses 212.
		' Select the shifted source outputs with $21 and start RAM at byte zero.
		config.initialization = [..
			TDisplayInitCommand.Create($01, [Byte($f9), Byte(0), Byte(0)]), ..
			TDisplayInitCommand.Create($11, [Byte($03)]), ..
			TDisplayInitCommand.Create($3c, [Byte($05)]), ..
			TDisplayInitCommand.Create($21, [Byte(0), Byte($80)]), ..
			TDisplayInitCommand.Create($18, [Byte($80)])]
		Return config
	End Function
End Type

Type TSSD1680Display Extends TSSD168xDisplay
	Rem
	bbdoc: Describes a display on a configured SPI bus.
	param: SPI controller index.
	param: Active-low chip-select GPIO.
	param: Data/command GPIO.
	param: Active-low reset GPIO.
	param: Active-high BUSY input GPIO.
	param: Panel configuration. Rows are padded to whole bytes.
	returns: The display or Null for invalid settings.
	End Rem
	Function Create:TSSD1680Display(controller:Int, chipSelectPin:UInt, dataCommandPin:UInt, ..
			resetPin:UInt, busyPin:UInt, config:TSSD1680Config)
		If Not config Or config.width > 176 Or config.columnOffset > 176 - config.width Or ..
				config.height > 296 Then Return Null
		Local display:TSSD1680Display = New TSSD1680Display
		If Not Configure(display, controller, chipSelectPin, dataCommandPin, resetPin, busyPin, config) Then Return Null
		Return display
	End Function
End Type
?
