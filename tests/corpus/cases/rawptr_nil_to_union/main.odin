package main
main :: proc() {
U :: union {int, bool}
x := U(nil)
_ = x
}
