package main
f_poly :: proc(x: $T) -> T {
return x
}
f :: proc{f_poly}
main :: proc() {
a := f(3)
_ = a
}
