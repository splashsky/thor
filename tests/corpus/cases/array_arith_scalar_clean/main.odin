package main
main :: proc() {
x: [3]int = {1, 2, 3}
y := x + 1
z := 2 * x
_, _ = y, z
}
