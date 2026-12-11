' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Import BRL.StandardIO
Import Embedded.Graphics2D.Sprite
Import "korvo_strip_benchmark_core.bmx"

Type TNeedleScene Implements IEmbedded2DScene
	Field data:Byte[32 + 9 * 89 * 3 + 2 * 89]
	Field sheet:TEmbeddedSpriteSheet
	Field needleX:Int = 400, needleY:Int = 240
	Field angle10:Int
	Field needleUs:ULong
	Field solidStrip:Int
	Field mode:Int
	Field backgroundUs:ULong, outlineUs:ULong, hubUs:ULong, viewportUs:ULong

	Method Prepare(control:Int = 0)
		mode = control
		data[0] = 69; data[1] = 66; data[2] = 73; data[3] = 49
		data[4] = 1; data[8] = 9; data[10] = 89
		data[12] = DisplayPixelFormatRGB888; data[16] = 27; data[20] = 32
		If mode = 1 Then
			data[6] = EmbeddedImageFlagMask
			data[24] = 2
			Local maskStart:Int = 32 + 9 * 89 * 3
			data[28] = maskStart & 255
			data[29] = maskStart Shr 8
		End If
		For Local y:Int = 0 Until 89
			For Local x:Int = 0 Until 9
				If mode = 2 Then Continue
				If Abs(x - 4) > 1 + y / 24 Then Continue
				Local offset:Int = 32 + (y * 9 + x) * 3
				data[offset] = 255
				data[offset + 1] = 60 + 19 * x
			Next
		Next
		Local image:TEmbeddedImage = TEmbeddedImage.Create(Varptr data[0], data.Length)
		sheet = TEmbeddedSpriteSheet.CreateGrid(image, 9, 89, 0, 1, 0, 0, 4, 78)
		If Not sheet Then RuntimeError "Needle asset"
	End Method

	Method DrawScene(g:TEmbedded2DContext, x:Int, y:Int, width:Int, height:Int)
		Local begin:ULong = MonotonicMicroseconds()
		g.SetViewport(x, y, width, height)
		Local t0:ULong = MonotonicMicroseconds()
		If Not solidStrip Then
			g.SetColorValue($102030)
			g.FillRect(310, 150, 181, 181)
		End If
		Local t1:ULong = MonotonicMicroseconds()
		g.SetColorValue($7290a0)
		g.DrawCircle(400, 240, 83)
		Local t2:ULong = MonotonicMicroseconds()
		g.SetColorValue($ffffff)
		Local start:ULong = MonotonicMicroseconds()
		If mode <> 3 Then sheet.DrawRotated(g, 0, needleX, needleY, angle10, 0, 255, 0)
		needleUs :+ MonotonicMicroseconds() - start
		Local t3:ULong = MonotonicMicroseconds()
		g.FillCircle(400, 240, 4)
		hubUs :+ MonotonicMicroseconds() - t3
		viewportUs :+ t0 - begin
		backgroundUs :+ t1 - t0
		outlineUs :+ t2 - t1
	End Method
End Type
