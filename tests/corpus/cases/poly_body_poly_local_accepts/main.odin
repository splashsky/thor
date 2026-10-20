package main
f :: proc(x: $T) -> T {
y: T = x
return y + 1
}
main :: proc() {
a := f(1)
_ = a
}
