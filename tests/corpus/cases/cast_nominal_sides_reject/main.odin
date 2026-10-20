package main
S :: struct {v: int}
U :: union {int, string}
main :: proc() {
s := S{1}
x := U(s)
_ = x
}
