package main
a :: proc(left: $T, right: $U) -> T {return left}
b :: proc(x: int, y: bool) -> bool {return true}
g :: proc{a, b}
main :: proc() {x: bool; first: bool = g(x, right=2); second: bool = g(1, y=x); _, _ = first, second}
