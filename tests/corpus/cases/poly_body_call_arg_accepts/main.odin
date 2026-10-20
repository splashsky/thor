package main
g :: proc(a: int) {
_ = a
}
f :: proc(x: $T) {
g(x)
}
main :: proc() {
f(1)
}
