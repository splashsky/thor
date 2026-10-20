package main
f_int :: proc(x: int) -> int {
return x + 1
}
f :: proc{f_int}
main :: proc() {
a := f(3, 4)
_ = a
}
