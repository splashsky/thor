package main
identity :: proc(x: $T) -> T {return x}
integer :: proc(x: int) -> int {return x}
inner :: proc{identity, integer}
outer :: proc{inner}
main :: proc() {}
