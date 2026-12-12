' Copyright (c) 2026 Bruce A Henderson and contributors
' SPDX-License-Identifier: Zlib
SuperStrict

Rem
bbdoc: Shared RGB565 colour selection for black, white and red e-paper.
End Rem
Module Embedded.Drivers.Display.BWR
?embedded

Rem
bbdoc: Map a little-endian RGB565 pixel to black (0), white (1) or red (2).
End Rem
Function BWRPaletteIndex:Byte(source:Byte Ptr)
	Local rgb:Int = Int(source[0]) | (Int(source[1]) Shl 8)
	Local r:Int = ((rgb Shr 11) & 31) * 255 / 31
	Local g:Int = ((rgb Shr 5) & 63) * 255 / 63
	Local b:Int = (rgb & 31) * 255 / 31
	' Maximize the decrease in squared distance relative to black.
	Local redScore:Int = 2 * r - 255
	Local whiteScore:Int = redScore + 2 * g - 255 + 2 * b - 255
	If whiteScore > 0 And whiteScore >= redScore Then Return 1
	If redScore > 0 Then Return 2
	Return 0
End Function
?
