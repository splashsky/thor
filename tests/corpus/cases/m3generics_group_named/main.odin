package main
a :: proc(left: $T, right: int) -> bool {return true}
b :: proc(left: int, right: bool) -> int {return 1}
g :: proc{a, b}
main :: proc() {x: bool = g(right=2, left=true); y: int = g(right=true, left=2); _ = x; _ = y}
