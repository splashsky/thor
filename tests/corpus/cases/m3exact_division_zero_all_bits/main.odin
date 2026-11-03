package m3exact_division_zero_all_bits

main :: proc() {
	#assert(15 / 0 == -1 && 15 % 0 == 15 && 15 %% 0 == 15)
}
