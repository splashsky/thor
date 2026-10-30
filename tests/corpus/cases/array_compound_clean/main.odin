package main
main :: proc() {
x: [3]int = {1, 2, 3}
y: [3]int = {4, 5, 6}
x += y
x *= 2
_ = x
}
