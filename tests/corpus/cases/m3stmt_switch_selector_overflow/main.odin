package m3stmt_switch_selector_overflow

probe :: proc() {
	switch 9223372036854775808 {case:}
	switch (9223372036854775808) {case:}
}

main :: proc() {}
