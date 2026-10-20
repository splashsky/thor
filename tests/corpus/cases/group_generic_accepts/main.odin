package main
c_int :: proc(a: i32) -> i32 {
return a
}
g_poly :: proc(a: $T) -> T {
return a
}
mix :: proc{c_int, g_poly}
main :: proc() {
a := mix("s")
_ = a
}
