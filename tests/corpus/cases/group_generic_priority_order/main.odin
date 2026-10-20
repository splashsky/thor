package main
g_poly :: proc(a: $T) -> T {
return a
}
c_int :: proc(a: i32) -> i32 {
return a
}
mix :: proc{g_poly, c_int}
main :: proc() {
a := mix(1)
_ = a
}
