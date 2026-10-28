package main
main :: proc() {
f :: proc(p: rawptr) { _ = p }
x: int
f(&x)
}
