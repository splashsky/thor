package main
p :: proc(a: i32) -> i32 {
return a
}
g :: proc(a: $T) -> T {
return a
}
mix :: proc{p, g}
main :: proc() {
mix(1, 2, 3)
}
