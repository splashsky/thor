package main
main :: proc() {
x: [3]int = {1, 2, 3}
y: [2]int = {1, 2}
x += y
_ = x
}
