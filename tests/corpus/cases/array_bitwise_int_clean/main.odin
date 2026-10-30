package main
main :: proc() {
x: [3]int = {1, 2, 3}
y: [3]int = {4, 5, 6}
z := x & y
w := x & 1
_, _ = z, w
}
