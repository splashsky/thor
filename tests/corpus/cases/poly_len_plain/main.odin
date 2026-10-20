package main
f :: proc($K: int, N: int, v: [N]int) {
_, _, _ = K, N, v
}
main :: proc() {
buf: [3]int
f(1, 3, buf)
}
