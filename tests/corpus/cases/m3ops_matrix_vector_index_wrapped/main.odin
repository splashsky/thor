package main

column :: proc(m: matrix[2, 3]f32) -> [2]f32 {
	return ((m)[(2)])
}

row :: proc(m: #row_major matrix[2, 3]f32) -> [3]f32 {
	return ((m)[(1)])
}

main :: proc() {}
