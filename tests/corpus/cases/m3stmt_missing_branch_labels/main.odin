package p

main :: proc() {
	for {
		if true {break lost}
		(1 == 1) or_continue gone
		(1 == 1) or_break absent
	}
}
