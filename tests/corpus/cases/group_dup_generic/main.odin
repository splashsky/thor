package main
g_a :: proc(a: $T) -> T {
return a
}
g_b :: proc(a: $U) -> U {
return a
}
mix :: proc{g_a, g_b}
main :: proc() {
mix(1)
}
