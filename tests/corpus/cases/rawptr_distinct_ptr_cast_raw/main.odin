package main
main :: proc() {
P :: distinct ^int
a:P
b:=cast(rawptr)a
_ = b
}
