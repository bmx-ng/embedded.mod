SuperStrict
Framework BRL.StandardIO
Import Embedded.Graphics2D

' Four pixels, one row. Each format should preserve the same coverage endpoints.
Function CheckFont(bits:Int)
	Local data:Byte[] = New Byte[50]
	data[0]=69; data[1]=66; data[2]=70; data[3]=50
	data[4]=2; data[6]=bits; data[8]=1; data[12]=1; data[16]=1; data[18]=16
	data[20]=65; data[24]=32; data[28]=48; data[32]=65
	data[40]=4; data[41]=1; data[44]=4
	data[45]=bits/2; data[46]=bits/2
	If bits = 2 Then
		data[48]=$1b
	Else
		data[48]=$05; data[49]=$af
	End If
	Local font:TBitmapFont = TBitmapFont.Create(Varptr data[0],data.Length)
	If Not font Then RuntimeError "Coverage font rejected"
	Local x0:Int, y0:Int, x1:Int, y1:Int
	' B falls back to A. Addition/removal must cover a glyph wider than its advance.
	data[42] = $ff
	data[44] = 2
	If Not font.TextChangeBounds("AB", "ABA", x0, y0, x1, y1) Or ..
			x0 <> 3 Or x1 <> 7 Or y0 <> 0 Or y1 <> 1 Then RuntimeError "Appended glyph bounds"
	If Not font.TextChangeBounds("AA", "", x0, y0, x1, y1) Or ..
			x0 <> -1 Or x1 <> 5 Then RuntimeError "Removed glyph bounds"
	If Not font.TextChangeBounds("AB", "BA", x0, y0, x1, y1) Or x0 <> x1 Then RuntimeError "Fallback equivalence"
	If font.TextChangeBounds("AA", "A~nA", x0, y0, x1, y1) Then RuntimeError "Multiline fallback"
	data[42] = 0
	data[44] = 4
	For Local fmt:Int = 1 To 4
		Local physical:TDisplayBuffer = TDisplayBuffer.Create(4,4,fmt)
		Local g:TEmbedded2DContext = TEmbedded2DContext.Create(physical)
		g.SetFont(font)
		g.SetColorValue($ffffff)
		g.DrawText("A",0,0)
		Local levels:UInt[4]
		For Local x:Int = 0 Until 4
			levels[x] = physical.Pixel(x,0)
		Next
		If levels[0] Or Not levels[3] Then RuntimeError "Coverage endpoints"
		If fmt = DisplayPixelFormatRGB888 And (levels[1] <> $555555 Or levels[2] <> $aaaaaa) Then RuntimeError "Coverage blend"
		If fmt = DisplayPixelFormatMono1 And (levels[1] Or Not levels[2]) Then RuntimeError "Mono threshold"
		physical.Clear()
		g.SetRotation(90)
		g.SetViewport(1,0,3,1)
		g.DrawText("A",0,0)
		For Local x:Int = 0 Until 4
			If physical.Pixel(3,x) <> levels[x] Then RuntimeError "Rotated glyph coverage"
		Next
	Next
	data[6]=3
	If TBitmapFont.Create(Varptr data[0],data.Length) Then RuntimeError "Unsupported coverage depth"
End Function
Function CheckProportionalDamage()
	' One-pixel A and B with advances 2 and 5. Changing A to B moves the
	' common suffix. Its old and new pixels both have to be repainted.
	Local data:Byte[] = New Byte[66]
	data[0]=69; data[1]=66; data[2]=70; data[3]=49; data[4]=1
	data[8]=2; data[12]=1; data[16]=1; data[18]=16; data[24]=32; data[28]=64
	For Local i:Int = 0 Until 2
		Local record:Int = 32 + i * 16
		data[record]=65+i; data[record+4]=i; data[record+8]=1; data[record+9]=1
		data[record+12]=2+3*i; data[record+13]=1; data[record+14]=1; data[64+i]=$80
	Next
	Local font:TBitmapFont = TBitmapFont.Create(Varptr data[0], data.Length)
	Local left:Int, top:Int, right:Int, bottom:Int
	If Not font Or Not font.TextChangeBounds("AAA", "ABA", left, top, right, bottom) Or ..
			left <> 2 Or right <> 8 Or top <> 0 Or bottom <> 1 Then RuntimeError "Shifted suffix bounds"
End Function

Function CheckRGB565Masks()
	Local mask:Byte[] = [Byte($05),Byte($af),Byte($73),Byte($c0),Byte($ff),Byte($28),Byte($41),Byte($80)]
	Local storage:Byte[64]
	Local aligned:TDisplayBuffer = TDisplayBuffer.Create(7,3,DisplayPixelFormatRGB565)
	Local unaligned:TDisplayBuffer = TDisplayBuffer.CreateExternal(7,3,DisplayPixelFormatRGB565,Varptr storage[1],15)
	Local wire:TDisplayBuffer = TDisplayBuffer.Create(7,3,DisplayPixelFormatRGB565BE)
	For Local left:Int = 0 Until 7
		For Local right:Int = left+1 To 7
			For Local target:TDisplayBuffer = EachIn [aligned,unaligned,wire]
				For Local y:Int = 0 Until 3
					For Local x:Int = 0 Until 7
						target.SetPixel(x,y,UInt($133771 + x*$10210 + y*$21004))
					Next
				Next
				target.DrawCoverageMask(Varptr mask[0],4,7,2,4,0,1,1,left,0,right,3,$f6bf2b)
			Next
			For Local y:Int = 0 Until 3
				For Local x:Int = 0 Until 7
					If aligned.Pixel(x,y) <> unaligned.Pixel(x,y) Or aligned.Pixel(x,y) <> wire.Pixel(x,y) Then RuntimeError "RGB565 clip/stride"
				Next
			Next
		Next
	Next
End Function
CheckProportionalDamage()
CheckRGB565Masks()
CheckFont(2)
CheckFont(4)
Print "Coverage font: PASS"
