package main
main :: proc() {
p:rawptr
q := cast([^]int)p
_ = q
}
