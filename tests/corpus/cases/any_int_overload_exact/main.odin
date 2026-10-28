package main
f :: proc(#any_int x: int) -> int {return 1}
g :: proc(x: u8) -> string {return "g"}
h :: proc{f, g}
main :: proc() { x: u8 = 3; y: string = h(x); _ = y }
