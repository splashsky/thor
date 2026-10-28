package main
main :: proc() {
f :: proc(p:rawptr) -> rawptr { return p }
_ = f(nil)
}
