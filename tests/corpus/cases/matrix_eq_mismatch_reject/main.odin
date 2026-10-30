package main
main :: proc() {
a := matrix[2, 2]f32{1, 2, 3, 4}
b := matrix[2, 3]f32{1, 2, 3, 4, 5, 6}
ok := a == b
_ = ok
}
