package main
main :: proc() {
x: i32: -2
b :: x & 1.0
#assert(b == 0)
}
