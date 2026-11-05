package main
f :: proc(a, #any_int b: (string)) {}
g :: proc(#any_int a, #no_alias b: (i64)) {}
h :: proc() -> (first, #no_alias second: (int)) { return (1), (2) }
main :: proc() { (g)((u8)((1)), (u8)((2))) }
