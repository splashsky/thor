package main
f :: proc(#any_int x: int) -> int {return 1}
g :: proc(#any_int x: i64) -> string {return "g"}
h :: proc{f, g}
main :: proc() { x: u8 = 3; y := h(x); _ = y }
