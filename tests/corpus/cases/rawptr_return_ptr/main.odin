package main
main :: proc() {
f :: proc(p: ^int) -> rawptr { return p }
_ = f
}
