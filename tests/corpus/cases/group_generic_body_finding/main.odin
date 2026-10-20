package main
f_int :: proc(x: int) -> int {
return x + 1
}
f_poly :: proc(x: $T) -> T {
return undefined_name
}
f :: proc{f_int, f_poly}
main :: proc() {
a := f("s")
_ = a
}
