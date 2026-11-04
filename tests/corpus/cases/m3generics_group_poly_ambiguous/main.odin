package main

a :: proc(x: $T, y: int) -> bool {return false}
b :: proc(x: int, y: $U) -> int {return 1}
g :: proc{a, b}
main :: proc() {_ = g(3, 3)}
