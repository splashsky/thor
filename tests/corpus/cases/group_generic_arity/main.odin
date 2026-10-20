package main
g1 :: proc(a: $T) -> T {
return a
}
g2 :: proc(a: $U, b: U) -> U {
return a
}
mix :: proc{g1, g2}
main :: proc() {
a := mix(1)
_ = a
}
