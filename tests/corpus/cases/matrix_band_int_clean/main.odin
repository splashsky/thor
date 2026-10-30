package main
main :: proc() {
a := matrix[2, 2]i32{1, 2, 3, 4}
b := matrix[2, 2]i32{5, 6, 7, 8}
c := a & b
d := a & 1
_, _ = c, d
}
