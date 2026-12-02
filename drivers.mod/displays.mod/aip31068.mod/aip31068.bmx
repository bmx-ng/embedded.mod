' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: AiP31068L character LCDs on a portable I2C bus.
about: A 16x2 panel renders glyphs from its own character ROM. This
module writes character cells and needs no framebuffer. The application
configures the I2C bus first.
End Rem
Module Embedded.Drivers.Displays.AIP31068
?embedded

Import Embedded.Hardware.I2C
Import Embedded.System.Time

Const AIP31068DefaultAddress:UInt = $3e

Type TAIP31068Display
	Private
	Field controller:Int
	Field address:UInt
	Field initialized:Int
	Field transfer:Byte[17]

	Public
	Rem
	bbdoc: Describes an AiP31068L 16x2 LCD on an initialized I2C bus.
	param: I2C controller index.
	param: Seven-bit LCD address.
	returns: The LCD description, or Null for invalid settings.
	End Rem
	Function Create1602:TAIP31068Display(controller:Int, address:UInt = AIP31068DefaultAddress)
		If controller < 0 Or controller >= I2CControllerCount() Or address < $08 Or address > $77 Then Return Null
		Local display:TAIP31068Display = New TAIP31068Display
		display.controller = controller
		display.address = address
		Return display
	End Function

	Rem
	bbdoc: Selects two rows, clears the LCD, and enables text without a cursor.
	returns: True if every I2C command succeeded.
	End Rem
	Method Initialize:Int()
		initialized = False
		' Power-on sequence from the Waveshare LCD1602 reference.
		SleepMilliseconds(50)
		For Local attempt:Int = 0 Until 3
			If Not Command($28) Then Return False
			SleepMilliseconds(5)
		Next
		If Not Command($08) Or Not Command($01) Then Return False
		SleepMicroseconds(2000)
		initialized = Command($06) And Command($0c)
		Return initialized
	End Method

	Rem
	bbdoc: Returns the number of visible character columns.
	End Rem
	Method Columns:Int()
		Return 16
	End Method

	Rem
	bbdoc: Returns the number of visible character rows.
	End Rem
	Method Rows:Int()
		Return 2
	End Method

	Rem
	bbdoc: Clears the screen and returns the cursor to the first cell.
	End Rem
	Method Clear:Int()
		If Not initialized Or Not Command($01) Then Return False
		SleepMicroseconds(2000)
		Return True
	End Method

	Rem
	bbdoc: Shows or hides the text while preserving its contents.
	param: True to show the text.
	End Rem
	Method SetEnabled:Int(enabled:Int)
		If Not initialized Then Return False
		If enabled Then Return Command($0c)
		Return Command($08)
	End Method

	Rem
	bbdoc: Writes text from a character cell and clips it at the end of the row.
	param: Zero-based column.
	param: Zero-based row.
	param: Text. Non-ASCII characters and control codes are replaced with question marks.
	returns: True on success.
	End Rem
	Method WriteAt:Int(column:Int, row:Int, text:String)
		If Not ValidCell(column, row) Then Return False
		Local count:Int = Min(text.length, Columns() - column)
		If Not count Then Return True
		Return WriteCells(column, row, text, count)
	End Method

	Rem
	bbdoc: Replaces a whole row, padding shorter text with spaces.
	param: Zero-based row.
	param: Text. Each LCD cell uses one character-ROM code.
	returns: True on success.
	End Rem
	Method WriteRow:Int(row:Int, text:String)
		If Not ValidCell(0, row) Then Return False
		Return WriteCells(0, row, text, Columns())
	End Method

	Private
	Method ValidCell:Int(column:Int, row:Int)
		Return initialized And column >= 0 And column < Columns() And row >= 0 And row < Rows()
	End Method

	Method WriteCells:Int(column:Int, row:Int, text:String, count:Int)
		' DDRAM starts at $00 on row zero and $40 on row one.
		If Not Command(Byte($80 | (row Shl 6) | column)) Then Return False
		transfer[0] = $40
		For Local index:Int = 0 Until count
			Local glyph:Int = $20
			If index < text.length Then
				glyph = text[index]
				If glyph < $20 Or glyph > $7e Then glyph = $3f
			End If
			transfer[index + 1] = Byte(glyph)
		Next
		Return Send(count + 1)
	End Method

	Method Command:Int(value:Byte)
		transfer[0] = $80
		transfer[1] = value
		Return Send(2)
	End Method

	Method Send:Int(length:Int)
		' Allow more than one scheduler tick on the Nano's 100 Hz build.
		Return I2CWriteTimeout(controller, address, Varptr transfer[0], length, 20000) = length
	End Method
End Type
?
