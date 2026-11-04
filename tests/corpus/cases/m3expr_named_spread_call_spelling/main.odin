package main

f :: proc(x, y: int) -> (int, bool) {return 1, true}
variadic :: proc(xs: ..int) -> (int, bool) {return 1, true}

bad_named :: proc() -> (int, string) {return f(y=2,x=1)}
bad_spread :: proc(xs: []int) -> (int, string) {return variadic(..xs)}
main :: proc() {}
