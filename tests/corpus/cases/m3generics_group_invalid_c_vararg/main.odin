package main
a :: proc(#c_vararg x: int, y: $T) -> T {return y}
b :: proc(x: int, y: bool) -> int {return x}
g :: proc{a, b}
main :: proc() {}
