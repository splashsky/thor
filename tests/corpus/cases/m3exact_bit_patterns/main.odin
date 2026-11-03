package m3exact_bit_patterns

main :: proc() {
	#assert(0h3C00 == 1.0 && 0h3F800000 == 1.0 && 0h3ff0000000000000 == 1.0)
	#assert(~u8(1) == 254 && ~i8(1) == -2)
}
