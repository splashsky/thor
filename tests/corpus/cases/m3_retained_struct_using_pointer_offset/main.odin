package main

Inner :: struct {x: u32}
Outer :: struct {using i: ^Inner}
#assert(offset_of(Outer, x) == 0)

main :: proc() {}
