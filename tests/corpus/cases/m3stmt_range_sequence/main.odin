package m3stmt_range_sequence

main :: proc() {
	for c, i in "hé" {
		#assert(type_of(c) == rune)
		#assert(type_of(i) == int)
		_, _ = c, i
	}
	_ = proc(s: []proc()) {
		for v, i in s {
			#assert(type_of(v) == proc())
			#assert(type_of(i) == int)
			_, _ = v, i
		}
	}
	_ = proc(s: [dynamic; 4]proc()) {
		for v, i in s {
			_, _ = v, i
		}
	}
}
