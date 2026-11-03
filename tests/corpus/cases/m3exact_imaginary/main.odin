package m3exact_imaginary

main :: proc() {
	#assert(1e+i != 1e+i)
	#assert(1e+j != 1e+j)
	#assert(1e+k != 1e+k)
	#assert(123i == 123i && 123j == 123j && 123k == 123k)
	#assert(2i * 3i == -6)
	#assert(1i * 1j == 1k && 1j * 1i == -1k)
}
