SuperStrict

Rem
bbdoc: Fixed-width integer helpers for embedded processors.
End Rem
Module Embedded.Math.Integer

ModuleInfo "LPCompatible: 1"

Rem
bbdoc: Restricts a value to an inclusive range. The lower bound must not exceed the upper bound.
End Rem
Function ClampInt:Int(value:Int, lower:Int, upper:Int)
    If value < lower Then Return lower
    If value > upper Then Return upper
    Return value
End Function
