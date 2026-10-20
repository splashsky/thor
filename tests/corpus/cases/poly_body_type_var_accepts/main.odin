package main
f :: proc(x: $T) -> T {
y: T = x
return y
}
main :: proc() {
a := f(3)
_ = a
}

