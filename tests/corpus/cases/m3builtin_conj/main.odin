package main

C :: 1 + 2i
Q :: 1 + 2i + 3j + 4k
#assert(conj(C) == 1 - 2i)
#assert(conj(Q) == 1 - 2i - 3j - 4k)

Complex :: distinct complex128
apply :: proc(c: Complex, q: quaternion256, values: [2]complex128) {
	#assert(type_of(conj(c)) == Complex)
	#assert(type_of(conj(q)) == quaternion256)
	#assert(type_of(conj(values)) == [2]complex128)
}

main :: proc() {}
