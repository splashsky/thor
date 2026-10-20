package main
S :: struct{x: i32}
p :: proc(a: S) -> i32 {
return a.x
}
mix :: proc{p}
main :: proc() {
mix(1)
}
