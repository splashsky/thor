package main
c_int :: proc(a: i32) -> i32 {
return a
}
g_poly :: proc(a: $T) -> T {
bad := a + 1
return bad
}
mix :: proc{c_int, g_poly}
main :: proc() {
a := mix(1)
_ = a
}
