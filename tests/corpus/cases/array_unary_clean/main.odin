package main
main :: proc() {
x: [3]int = {1, 2, 3}
y := -x
z := +x
w := ~x
_, _, _ = y, z, w
}
