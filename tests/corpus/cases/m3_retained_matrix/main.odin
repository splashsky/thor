package main

Scalar :: distinct f32
A :: matrix[2, 3]Scalar
B :: matrix[2, 3]Scalar
#assert(A == B)
#assert(matrix[2, 3]f32 == #column_major matrix[2, 3]f32)
#assert(matrix[2, 3]f32 != #row_major matrix[2, 3]f32)
#assert(#row_major #column_major matrix[2, 3]f32 == #row_major matrix[2, 3]f32)
#assert(size_of(#row_major matrix[2, 3]complex64) == 48)
#assert(align_of(matrix[2, 3]complex64) == 4)
#assert(size_of(matrix[8, 8]u8) == 64)

main :: proc() {}
