package main
main :: proc() {
a := matrix[2, 2]f32{1, 2, 3, 4}
b := matrix[2, 2]f32{5, 6, 7, 8}
a += b
a -= b
a *= b
a += 1
i := matrix[2, 2]i32{1, 2, 3, 4}
j := matrix[2, 2]i32{5, 6, 7, 8}
i &= j
_, _ = a, i
}
