package main

a :: proc(x: $T, y: int) -> bool {return false}
b :: proc(x: int, y: $U) -> int {return 1}
g :: proc{a, b}
main :: proc() {x, y: bool; _ = g(x, y)}
