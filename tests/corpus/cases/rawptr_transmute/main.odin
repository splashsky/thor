package main
main :: proc() {
p: rawptr
u := transmute(uintptr)p
_ = u
}
