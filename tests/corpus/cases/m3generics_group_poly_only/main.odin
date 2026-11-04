package main

a :: proc(x: $T, y: $U) -> T {return x}
b :: proc(x: $V, y: int) -> bool {return true}
g :: proc{a, b}
main :: proc() {a, b: bool; _ = g(a, b)}
