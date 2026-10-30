package main
f :: proc(x: int) -> int {
return x
}
main :: proc() {
w := f(x = 1, 2 + 3)
_ = w
}
