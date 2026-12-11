SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Display.Fonts.Spleen.Size8x16
Import Embedded.Graphics2D
Import Embedded.System.Time
Import "axs15231b_jc3248w535c_setup.bmx"

OpenJC3248W535CPanel()
SetFont(Spleen8x16Font())
Local colors:Int[] = [$ff0000, $00ff00, $0000ff, $ffffff, $000000]
Local labels:String[] = ["RED", "GREEN", "BLUE", "WHITE", "BLACK"]
For Local band:Int = 0 Until colors.length
	Local top:Int = band * 96
	SetColor(colors[band] Shr 16, (colors[band] Shr 8) & $ff, colors[band] & $ff)
	FillRect(0, top, GraphicsWidth(), 96)
	If band = 1 Or band = 3 Then
		SetColor(0, 0, 0)
	Else
		SetColor(255, 255, 255)
	End If
	DrawText(labels[band], 18, top + 39)
Next
SetColor(255, 255, 0)
DrawRect(0, 0, GraphicsWidth(), GraphicsHeight())
DrawRect(5, 5, GraphicsWidth() - 10, GraphicsHeight() - 10)
DrawText("JC3248W535C TOP", 18, 16)
DrawLine(-8, 55, 9, 55)
DrawLine(GraphicsWidth() - 10, 433, GraphicsWidth() + 8, 433)

If Present() <= 0 Then RuntimeError "JC3248W535C colour bars transfer failed"
EnableJC3248W535CBacklight()
Print "JC3248W535C colour bars presented"
While True
	SleepMilliseconds(1000)
Wend
