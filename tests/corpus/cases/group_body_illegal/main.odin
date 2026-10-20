package main
add_int :: proc(x: int) -> int {
return x
}
main :: proc() {
g := proc{add_int}
a := g(1)
_ = a
}
