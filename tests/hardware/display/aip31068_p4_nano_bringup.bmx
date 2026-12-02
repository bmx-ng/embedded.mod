SuperStrict

Framework BRL.StandardIO
Import Embedded.Drivers.Displays.AIP31068
Import Embedded.Drivers.Backlight.SN3193
Import Embedded.Hardware.I2C
Import Embedded.System.Time

' Nano P1. The onboard codec bus already has pull-ups.
Const Controller:Int = I2CController0
Const SDAPin:UInt = 7
Const SCLPin:UInt = 8

If Not I2CConfigurePins(Controller, SDAPin, SCLPin, False) Then RuntimeError "LCD1602 I2C pins"
Local actualRate:UInt = I2CInit(Controller, I2CSpeedStandard)
If Not actualRate Then RuntimeError "LCD1602 I2C init"

Local display:TAIP31068Display = TAIP31068Display.Create1602(Controller)
If Not display Or Not display.Initialize() Then RuntimeError "AiP31068L init at address 0x3E"
If Not display.WriteRow(0, "0123456789ABCDEF") Or Not display.WriteRow(1, "BlitzMax LCD1602") Then ..
	RuntimeError "AiP31068L text write"
Print "AiP31068L text written at " + actualRate + " Hz (0x3E)"

Local backlight:TSN3193Backlight = TSN3193Backlight.Create(Controller)
If Not backlight Or Not backlight.Initialize(100) Then RuntimeError "SN3193 init at address 0x6B"
Print "SN3193 initialized (0x6B)"
Local percent:Int = 100
While True
	If Not backlight.SetBrightness(percent) Then RuntimeError "SN3193 brightness write"
	If Not display.WriteRow(1, "Backlight " + percent + "%") Then RuntimeError "AiP31068L row update"
	Print "LCD1602 backlight " + percent + "%"
	SleepMilliseconds(4000)
	If percent = 100 Then percent = 20 Else percent = 100
Wend
