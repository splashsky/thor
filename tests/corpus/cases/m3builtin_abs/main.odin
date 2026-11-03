package main

A :: abs
#assert(A(-3) == 3)
#assert(abs(3) == 3)
#assert(abs(-3.5) == 3.5)
#assert(type_of(abs(i64(-3))) == i64)

apply_abs :: proc(x: i32, y: f64) -> (i32, f64) {
	return abs(x), abs(y)
}

main :: proc() {}
