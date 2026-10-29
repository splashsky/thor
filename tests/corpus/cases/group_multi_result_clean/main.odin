package main
a :: proc(x: int) -> (int, bool) { return x, true }
b :: proc(x: string) -> (string, bool) { return x, false }
f :: proc{a, b}
main :: proc() { x, y := f(1); _ = x + 1; _ = y }
