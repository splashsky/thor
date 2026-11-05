package main
f :: proc(x: ($T)) -> (T) {return x}
h :: proc(x: int) -> int {return x}
g :: (proc{f, h})
main :: proc() { _ = (g)((1), (2)) }
