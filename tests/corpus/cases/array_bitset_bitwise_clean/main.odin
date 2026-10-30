package main
main :: proc() {
	a: [2]bit_set[0..=3]
	b: [2]bit_set[0..=3]
	_ = a &~ b
}
