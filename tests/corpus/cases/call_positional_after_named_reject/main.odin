package main
f :: proc(x: int, y: int) -> int {
_, _ = x, y
return x
}
main :: proc() {
w := f(x = 1, 2)
_ = w
}
