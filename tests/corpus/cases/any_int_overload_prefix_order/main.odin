package main
f :: proc(#by_ptr #any_int x: int) -> int {return 1}
g :: proc(#any_int #by_ptr x: i64) -> int {return 2}
h :: proc{f, g}
main :: proc() { x: u8 = 3; y := h(x); _ = y }
