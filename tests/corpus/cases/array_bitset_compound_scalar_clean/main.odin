package main
main :: proc() {
	a: [2]bit_set[0..=3]
	b: bit_set[0..=3]
	a += b
	a &= b
}
