package m3exact_rational_precision

main :: proc() {
	#assert(1e-19727 * 1.0 != 0)
	#assert(1e-19729 * 1.0 == 0)
}
