package main
main :: proc() {
a := matrix[2, 2]f32{1, 2, 3, 4}
b := matrix[2, 2]f32{1, 2, 3, 4}
ok := a == b
same := a == 2
_, _ = ok, same
}
