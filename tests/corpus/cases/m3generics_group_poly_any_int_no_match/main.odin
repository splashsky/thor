package main
a :: proc(#any_int x: int, y: $T) -> T {return y}
b :: proc(x: int, y: bool) -> int {return x}
g :: proc{a, b}
main :: proc() {x: bool; y: bool; g(x, y)}
