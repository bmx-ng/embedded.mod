SuperStrict

Rem
bbdoc: Allocation-free integer sensor filtering.
End Rem
Module Embedded.Math.Filters

ModuleInfo "LPCompatible: 1"

Import Embedded.Math.Integer

Rem
bbdoc: Clamp a sensor reading and average it with the previous reading.
about: Both readings are bounded to 0..1000 before addition, avoiding overflow.
End Rem
Function FilterReading:Int(reading:Int, previous:Int)
    Return (ClampInt(reading, 0, 1000) + ClampInt(previous, 0, 1000)) / 2
End Function

Rem
bbdoc: Value state for a running two-reading filter.
End Rem
Struct SFilterState
    Field previous:Int
End Struct

Rem
bbdoc: Filter a reading and store it as the previous sample for the next call.
End Rem
Function FilterNext:Int(state:SFilterState Var, reading:Int)
    Local filtered:Int = FilterReading(reading, state.previous)
    state.previous = ClampInt(reading, 0, 1000)
    Return filtered
End Function
