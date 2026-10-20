package main
f :: proc($M: int, $N: int, a: [M]int, b: [N]int) {
_, _ = a, b
}
main :: proc() {
a: [2]int
b: [3]int
f(2, 3, a, b)
}
