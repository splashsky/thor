package main
main :: proc() {
a := [3]int{1, 2, 3}
for x, y, z in a {
_, _, _ = x, y, z
}
}
