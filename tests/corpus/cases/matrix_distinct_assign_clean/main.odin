package main
M :: distinct matrix[2, 2]f32
main :: proc() {
a := matrix[2, 2]f32{1, 2, 3, 4}
m: M = a
b: matrix[2, 2]f32 = m
_, _ = m, b
}
