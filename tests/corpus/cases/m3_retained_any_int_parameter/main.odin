package main

Index :: enum u8 {Zero, One}
Number :: distinct int
Integer_Procedure :: proc(#any_int value: int)
Multiple_Parameters :: proc(#any_int x, y: int)
Enum_Procedure :: proc(#any_int value: Index)
Named_Procedure :: proc(#any_int value: Number)
Rune_Procedure :: proc(#any_int value: rune)

#assert(proc(#any_int value: int) == proc(value: int))

main :: proc() {}
