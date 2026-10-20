package main
f :: proc($K: int, v: [M]int) {
_, _ = K, v
}
main :: proc() {
buf: [3]int
f(3, buf)
}
