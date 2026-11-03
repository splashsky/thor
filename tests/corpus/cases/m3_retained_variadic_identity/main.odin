package main

#assert(proc(x: int, y: ..u8) == proc(int, ..u8))
#assert(proc(..int) != proc([]int))
#assert(proc "c"(#c_vararg ..any) != proc "c"(..any))

main :: proc() {}
