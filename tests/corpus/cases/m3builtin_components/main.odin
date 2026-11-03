package main

R :: real
#assert(R(3) == 3)
#assert(imag(3) == 0)
#assert(real(1 + 2i) == 1)
#assert(imag(1 + 2i) == 2)
#assert(jmag(2i) == 0)
#assert(kmag(2i) == 0)
#assert(real(1 + 2i + 3j + 4k) == 1)
#assert(imag(1 + 2i + 3j + 4k) == 2)
#assert(jmag(1 + 2i + 3j + 4k) == 3)
#assert(kmag(1 + 2i + 3j + 4k) == 4)

check_types :: proc(c: complex64, q: quaternion128) {
	#assert(type_of(real(c)) == f32)
	#assert(type_of(imag(q)) == f32)
	#assert(type_of(jmag(q)) == f32)
	#assert(type_of(kmag(q)) == f32)
}

main :: proc() {}
