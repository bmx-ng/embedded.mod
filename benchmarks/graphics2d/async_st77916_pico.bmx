SuperStrict
Framework BRL.StandardIO
Import "pico_st77916_benchmark_core.bmx"

Delay 5000
RunCase(4000000, 4092)
RunCase(4000000, 25920)
RunCase(16000000, 25920)
RunCase(40000000, 25920)
' Reverse the mode order in the second 40 MHz comparison.
RunCase(40000000, 25920, True)
RunCase(40000000, 25920, True)
RunCase(40000000, 25920)
Print "PICO,done"
