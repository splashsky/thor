package main
S :: struct {v: int}
main :: proc() {
x := S{1}
x += 1
_ = x
}
