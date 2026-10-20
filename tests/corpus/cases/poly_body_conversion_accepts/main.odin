package main
f :: proc(x: $T) {
y: int = x
_ = y
}
main :: proc() {
f(1)
}
