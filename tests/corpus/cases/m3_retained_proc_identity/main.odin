package main

#assert(proc(a: int) == proc(b: int))
#assert(proc(x: int) == proc "odin"(int))
#assert(proc "c"(int) == proc "cdecl"(int))
#assert(proc(int) != proc "contextless"(int))
#assert(proc(x: int) -> (a: u8) == proc(int) -> u8)

main :: proc() {}
