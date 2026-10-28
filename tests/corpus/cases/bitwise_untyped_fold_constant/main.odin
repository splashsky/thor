package main
main :: proc() {
a: i32 : 7
b :: a & 1.0
#assert(b == 1)
}
