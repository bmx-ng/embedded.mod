SuperStrict
Framework BRL.StandardIO
Import Pico.System.Time
Import "pico_st77916_benchmark_core.bmx"

Delay 5000
Local systemHz:UInt = SystemClockFrequency()
' One low and one high PIO instruction for each quad clock.
Local fastestHz:UInt = systemHz / 2
Print "CLOCK,system_hz=" + systemHz + ",max_quad_hz=" + fastestHz
RunCase(40000000, 25920, True, $13579b)
RunCase(fastestHz, 25920, True, $13579b)
RunCase(fastestHz, 25920, True, $2468ac)
RunCase(40000000, 25920, True, $2468ac)
Print "PICO,done"
