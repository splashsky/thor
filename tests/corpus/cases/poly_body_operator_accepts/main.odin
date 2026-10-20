package main
f :: proc(x: $T) -> T {
return x + 1
}
main :: proc() {
a := f(1)
_ = a
}
