package main

read :: proc(value: matrix[2, 3]f32, row, column: int) -> f32 {
	return ((value)[(row), (column)])
}

main :: proc() {
	value: matrix[2, 3]f32
	_ = ((value)[(1), (2)])
}
