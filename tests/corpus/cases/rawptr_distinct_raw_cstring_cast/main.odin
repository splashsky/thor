package main
main :: proc() {
R :: distinct rawptr
a:R
b:=cast(cstring)a
_ = b
}
