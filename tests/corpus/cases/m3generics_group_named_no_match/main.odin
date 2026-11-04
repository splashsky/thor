package main
a :: proc(left: $T, right: int) -> bool {return true}
b :: proc(left: int, right: bool) -> int {return 1}
g :: proc{a, b}
main :: proc() {x: bool; y: bool; g(right=x, left=y)}
