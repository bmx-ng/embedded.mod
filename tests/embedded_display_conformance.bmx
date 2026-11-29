SuperStrict

Import BRL.StandardIO
Import Embedded.Drivers.Display
Import Embedded.Drivers.Displays.ILI9341
Import Embedded.Drivers.Displays.JD9853

Type TCapabilityDisplay Extends TDisplay
	Method Width:Int()
		Return 1
	End Method

	Method Height:Int()
		Return 1
	End Method

	Method PreferredPixelFormat:Int()
		Return DisplayPixelFormatMono1
	End Method

	Method PresentPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int)
		Return True
	End Method

	Method SetEnabled:Int(enabled:Int)
		Return True
	End Method
End Type

Type TLocalDisplay Extends TCapabilityDisplay
	Field output:TDisplayBuffer = TDisplayBuffer.Create(7, 5, DisplayPixelFormatRGB565)
	Field submissions:Int

	Method Width:Int() Override
		Return 7
	End Method

	Method Height:Int() Override
		Return 5
	End Method

	Method PreferredPixelFormat:Int() Override
		Return DisplayPixelFormatRGB565
	End Method

	Method Capabilities:Int() Override
		Return DisplayCapabilityPartialPresent | DisplayCapabilityLocalPresent
	End Method

	Method PresentLocalPixels:Int(pixels:Byte Ptr, stride:Int, format:Int, ..
			x:Int, y:Int, width:Int, height:Int) Override
		If format <> DisplayPixelFormatRGB565 Then Return DisplayErrorUnsupportedFormat
		If stride < width * 2 Then Return DisplayErrorInvalidArgument
		For Local row:Int = 0 Until height
			For Local column:Int = 0 Until width
				Local source:Byte Ptr = pixels + row * stride + column * 2
				Local value:UInt = UInt(Int(source[0]) & $ff) | (UInt(Int(source[1]) & $ff) Shl 8)
				Local red:UInt = ((value Shr 11) & $1f) Shl 3
				Local green:UInt = ((value Shr 5) & $3f) Shl 2
				Local blue:UInt = (value & $1f) Shl 3
				output.SetPixel(x + column, y + row, (red Shl 16) | (green Shl 8) | blue)
			Next
		Next
		submissions :+ 1
		Return True
	End Method
End Type

Local passed:Int = True

passed :& DisplayPixelFormatBits(DisplayPixelFormatMono1) = 1
passed :& DisplayPixelFormatBits(DisplayPixelFormatRGB565) = 16
passed :& DisplayPixelFormatBits(DisplayPixelFormatRGB888) = 24
passed :& DisplayMinimumStride(9, DisplayPixelFormatMono1) = 2
passed :& DisplayMinimumStride(3, DisplayPixelFormatRGB565) = 6
passed :& DisplayMinimumStride(3, DisplayPixelFormatRGB888) = 9
Local capabilityDisplay:TCapabilityDisplay = New TCapabilityDisplay
passed :& capabilityDisplay.Capabilities() = DisplayCapabilityPartialPresent
passed :& capabilityDisplay.HasCapability(DisplayCapabilityPartialPresent)
passed :& Not capabilityDisplay.HasCapability(DisplayCapabilityVSync)
passed :& Not capabilityDisplay.HasCapability(DisplayCapabilityDiscardPresent)
passed :& Not capabilityDisplay.HasCapability(DisplayCapabilityLocalPresent)
Local unsupportedRegion:TDisplayBuffer = TDisplayBuffer.Create(1, 1, DisplayPixelFormatMono1)
passed :& capabilityDisplay.PresentLocalRegion(unsupportedRegion, 0, 0) = DisplayErrorUnsupportedOperation

Local mono:TDisplayBuffer = TDisplayBuffer.Create(10, 4, DisplayPixelFormatMono1)
passed :& mono <> Null And mono.Size() = 8
mono.SetPixel(0, 0)
mono.SetPixel(9, 3)
passed :& mono.Pixel(0, 0) = 1 And mono.Pixel(9, 3) = 1
passed :& mono.Pixel(1, 0) = 0 And mono.Pixel(8, 3) = 0
mono.Clear()
passed :& mono.Pixel(0, 0) = 0 And mono.Pixel(9, 3) = 0
mono.FillRect(-2, -1, 5, 3)
passed :& mono.Pixel(0, 0) = 1 And mono.Pixel(2, 1) = 1
passed :& mono.Pixel(3, 1) = 0 And mono.Pixel(0, 2) = 0
mono.Clear()
mono.DrawLine(0, 0, 3, 3)
passed :& mono.Pixel(0, 0) = 1 And mono.Pixel(1, 1) = 1
passed :& mono.Pixel(2, 2) = 1 And mono.Pixel(3, 3) = 1
mono.Clear()
mono.DrawRect(-2, 1, 5, 3)
passed :& mono.Pixel(0, 1) = 1 And mono.Pixel(2, 1) = 1
passed :& mono.Pixel(2, 2) = 1 And mono.Pixel(1, 2) = 0
passed :& mono.Pixel(0, 3) = 1 And mono.Pixel(3, 1) = 0

Local rgb565:TDisplayBuffer = TDisplayBuffer.Create(2, 1, DisplayPixelFormatRGB565)
rgb565.SetPixel(0, 0, $ff0000)
rgb565.SetPixel(1, 0, $00ff00)
passed :& rgb565.Pixel(0, 0) = $ff0000
passed :& rgb565.Pixel(1, 0) = $00ff00
Local rgb565Fill:TDisplayBuffer = TDisplayBuffer.Create(5, 3, DisplayPixelFormatRGB565)
rgb565Fill.Clear($0000ff)
rgb565Fill.FillRect(1, 1, 3, 1, $ff0000)
passed :& rgb565Fill.Pixel(0, 0) = $0000ff And rgb565Fill.Pixel(4, 2) = $0000ff
passed :& rgb565Fill.Pixel(0, 1) = $0000ff And rgb565Fill.Pixel(4, 1) = $0000ff
passed :& rgb565Fill.Pixel(1, 1) = $ff0000 And rgb565Fill.Pixel(3, 1) = $ff0000
rgb565Fill.DrawRect(1, 0, 3, 3, $00ff00)
passed :& rgb565Fill.Pixel(1, 0) = $00ff00 And rgb565Fill.Pixel(3, 2) = $00ff00
passed :& rgb565Fill.Pixel(1, 1) = $00ff00 And rgb565Fill.Pixel(3, 1) = $00ff00
passed :& rgb565Fill.Pixel(2, 1) = $ff0000

Local rgb888:TDisplayBuffer = TDisplayBuffer.Create(1, 1, DisplayPixelFormatRGB888)
rgb888.SetPixel(0, 0, $123456)
passed :& rgb888.Pixel(0, 0) = $123456

Local externalBytes:Byte[] = New Byte[12]
Local external:TDisplayBuffer = TDisplayBuffer.CreateExternal(3, 2, DisplayPixelFormatRGB565, ..
	Varptr externalBytes[0], 6)
passed :& external <> Null And external.Size() = 12 And external.Bytes() = Null
external.SetPixel(1, 1, $ff0000)
passed :& external.Pixel(1, 1) = $ff0000
passed :& externalBytes[8] = 0 And (Int(externalBytes[9]) & $ff) = $f8
Local replacementBytes:Byte[] = New Byte[12]
passed :& external.RetargetExternal(Varptr replacementBytes[0])
external.SetPixel(0, 0, $0000ff)
passed :& external.Pixel(0, 0) = $0000ff And replacementBytes[0] <> 0
passed :& externalBytes[0] = 0 And externalBytes[1] = 0
passed :& Not external.RetargetExternal(Null) And Not rgb565.RetargetExternal(Varptr replacementBytes[0])
passed :& TDisplayBuffer.CreateExternal(3, 2, DisplayPixelFormatRGB565, ..
	Varptr externalBytes[0], 5) = Null

Local region:TDisplayBuffer = TDisplayBuffer.Create(3, 2, DisplayPixelFormatRGB565)
region.SetPixel(0, 0, $ff0000)
region.SetPixel(2, 1, $00ff00)
Local localDisplay:TLocalDisplay = New TLocalDisplay
passed :& capabilityDisplay.PresentLocalRegion(region, 0, 0) = DisplayErrorInvalidArgument
passed :& localDisplay.PresentLocalRegion(region, 5, 0) = DisplayErrorInvalidArgument
passed :& localDisplay.PresentLocalRegion(region, -1, 0) = DisplayErrorInvalidArgument
passed :& localDisplay.PresentLocalRegion(region, 4, 3) > 0
passed :& localDisplay.submissions = 1
passed :& localDisplay.output.Pixel(4, 3) = $ff0000
passed :& localDisplay.output.Pixel(6, 4) = $00ff00
passed :& localDisplay.output.Pixel(0, 0) = 0
Local paddedBytes:Byte[] = New Byte[16]
Local padded:TDisplayBuffer = TDisplayBuffer.CreateExternal(2, 2, DisplayPixelFormatRGB565, ..
	Varptr paddedBytes[0], 8)
padded.SetPixel(0, 1, $0000ff)
passed :& localDisplay.PresentLocalRegion(padded, 1, 1) > 0
passed :& localDisplay.output.Pixel(1, 2) = $0000ff
passed :& localDisplay.output.Pixel(2, 2) = 0
passed :& localDisplay.submissions = 2

If passed Then
	Print "Embedded display conformance test passed"
Else
	Print "Embedded display conformance test failed"
End If
