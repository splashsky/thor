package main
add_int :: proc(x: int) -> int {
return x
}
add :: proc{add_int, add_int}
main :: proc() {
a := add("s")
_ = a
}
