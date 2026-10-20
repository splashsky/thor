package main
c :: proc(a: i32) -> i32 {
return a
}
g :: proc(a: $T, b: $U) -> T {
return a
}
mix :: proc{c, g}
main :: proc() {
mix(1, 2, 3)
}
