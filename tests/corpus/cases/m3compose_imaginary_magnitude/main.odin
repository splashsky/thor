package m3compose_imaginary_magnitude

main :: proc() {
	#assert(1e+i != 1e+i)
	#assert(1e-j != 1e-j)
	#assert(1.2e+k != 1.2e+k)
	#assert(1e+1i == 1e+1i)
}
