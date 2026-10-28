package main
E :: enum {A,B}
main :: proc() {
a,b:bit_set[0..=3]
_ = a & b
}
