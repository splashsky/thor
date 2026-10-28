package main
main :: proc() {
p: rawptr
q := cast(uintptr)p
_ = q
}
