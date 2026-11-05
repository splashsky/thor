package main
S :: (struct {x: (int)})
f :: proc(a: (S) = ((S{(1)})), b := (([2]int{(2), (3)}))) -> (z := ((S{}))) { return }
g :: proc() -> (z: (S) = ((S{(4)}))) { return }
h :: proc() -> (x := (5), y: (int) = (3)) { return }
main :: proc() { _ = f(); _ = g() }
