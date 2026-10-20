package main
f :: proc(x: $T) -> T {
y := x
return y
}
main :: proc() {
a := f(3)
_ = a
}

