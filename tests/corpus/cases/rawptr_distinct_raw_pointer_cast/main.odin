package main
main :: proc() {
R :: distinct rawptr
a:R
b:=cast(^int)a
_ = b
}
