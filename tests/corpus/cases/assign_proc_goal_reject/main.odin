package main
P :: proc()
q :: proc() {}
main :: proc() {
x: P = q
x = 1
_ = x
}
