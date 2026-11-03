package m3exact_complex_arithmetic

main :: proc() {
	#assert((1 + 2i) * (3 + 4i) == -5 + 10i)
	#assert((1 + 2i) / (3 + 4i) == 0.44 + 0.08i)
	#assert((1 + 2i + 3j + 4k) / (1 + 2i + 3j + 4k) == 1)
	#assert(1i / 0i == 0 && 1j / 0j == 0)
	#assert((1e+i * 2i) != (1e+i * 2i))
}
