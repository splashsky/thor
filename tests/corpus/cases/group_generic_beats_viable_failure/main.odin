package main
p :: proc(a: i32, b: i32) -> i32 {
return a
}
g :: proc(a: $T, b: $U) -> T {
return a
}
mix :: proc{p, g}
main :: proc() {
mix("s", "s")
}
