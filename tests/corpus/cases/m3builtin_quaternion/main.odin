package main

#assert(quaternion(real=1, imag=2, jmag=3, kmag=4) == 1 + 2i + 3j + 4k)
#assert(quaternion(z=3, w=1, y=2, x=4) == 1 + 4i + 2j + 3k)
#assert(quaternion(real=i8(1), imag=i16(2), jmag=i32(3), kmag=i64(4)) == 1 + 2i + 3j + 4k)

Q :: distinct quaternion256
make_quaternion :: proc(value: f64) -> Q {
	return quaternion(real=value, imag=2, jmag=3, kmag=4)
}

main :: proc() {}
