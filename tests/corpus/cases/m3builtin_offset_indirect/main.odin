package main

Inner :: struct { value: int }
Outer :: struct { using inner: ^Inner }
#assert(offset_of(Outer, value) == 0)

main :: proc() {}
