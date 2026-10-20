package main
f :: proc(a: int, b: int = a) {
_, _ = a, b
}
main :: proc() {
f(1)
}
