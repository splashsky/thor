package main
E :: enum {A,B}
main :: proc() {
a:bit_set[0..=3]
b:int
_ = a & b
}
