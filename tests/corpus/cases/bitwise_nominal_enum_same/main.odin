package main
A :: distinct enum {A,B}
main :: proc() {
a:A
_ = a & a
}
