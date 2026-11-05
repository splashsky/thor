package main
f :: proc(#any_int value := ((i64)((0)))) {}
g :: proc(#any_int value := ((5))) {}
main :: proc() { (f)(); (g)() }
