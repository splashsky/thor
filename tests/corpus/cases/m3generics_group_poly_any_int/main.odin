package main
a :: proc(#any_int x: int, y: $T) -> T {return y}
b :: proc(x: i64, y: bool) -> int {return 1}
g :: proc{a, b}
main :: proc() {n: i8; value: bool; result: bool = g(n, value); _ = result}
