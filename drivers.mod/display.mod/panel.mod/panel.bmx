' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Shared configuration conventions for display controller panel presets.
End Rem
Module Embedded.Drivers.Display.Panel
?embedded

Import Embedded.Drivers.Display

Rem
bbdoc: A controller initialization command with optional parameters and settling time.
End Rem
Type TDisplayInitCommand
	Rem
	bbdoc: Controller command byte.
	End Rem
	Field command:Byte
	Rem
	bbdoc: Optional command arguments in controller wire order.
	End Rem
	Field parameters:Byte[]
	Rem
	bbdoc: Milliseconds to wait after the command.
	End Rem
	Field delayMilliseconds:Int

	Rem
	bbdoc: Creates one initialization command.
	param: Controller command byte.
	param: Optional command parameters in wire order.
	param: Milliseconds to wait after transmission.
	returns: The initialization command.
	End Rem
	Function Create:TDisplayInitCommand(command:Byte, parameters:Byte[] = Null, delayMilliseconds:Int = 0)
		Local result:TDisplayInitCommand = New TDisplayInitCommand
		result.command = command
		result.parameters = parameters
		result.delayMilliseconds = delayMilliseconds
		Return result
	End Function
End Type

Rem
bbdoc: Common geometry and initialization settings for a display panel.
about: Controller-specific configurations extend this type with settings for
their particular hardware. Offsets are in native display RAM coordinates.
End Rem
Type TDisplayPanelConfig
	Rem
	bbdoc: Visible native panel width in pixels.
	End Rem
	Field width:Int
	Rem
	bbdoc: Visible native panel height in pixels.
	End Rem
	Field height:Int
	Rem
	bbdoc: Horizontal offset of the visible raster in controller RAM.
	End Rem
	Field columnOffset:Int
	Rem
	bbdoc: Vertical offset of the visible raster in controller RAM.
	End Rem
	Field rowOffset:Int
	Rem
	bbdoc: Clockwise logical drawing orientation.
	End Rem
	Field orientation:Int = DisplayOrientation0
	Rem
	bbdoc: True when the panel requires controller output inversion.
	End Rem
	Field inverted:Int
	Rem
	bbdoc: Suggested transport clock frequency in hertz for this panel.
	End Rem
	Field recommendedBusHz:UInt
	Rem
	bbdoc: Ordered controller initialization commands.
	End Rem
	Field initialization:TDisplayInitCommand[]
End Type
?
