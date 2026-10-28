package main
main :: proc() {
x: int
p := cast(rawptr)&x
_ = p
}
