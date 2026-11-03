package main

Complex :: distinct complex128
#assert(complex(3, 4) == 3 + 4i)
#assert(complex(i8(3), i16(4)) == 3 + 4i)

make_complex :: proc(x: f64) -> Complex {
	return complex(x, 2)
}

main :: proc() {}
