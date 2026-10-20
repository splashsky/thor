package main
f :: proc(x: $T) -> (r: T) {
r = x
return
}
main :: proc() {
a := f(1)
_ = a
}
