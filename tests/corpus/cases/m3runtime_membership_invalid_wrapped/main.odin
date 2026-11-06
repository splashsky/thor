package main

check :: proc(s: bit_set[0..=7], x: f64) {
	_ = (x) in (s)
}
