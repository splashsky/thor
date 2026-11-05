package p

f :: proc(x: u8, n: uint) -> u8 {
	a := ((x) >> (4))
	b := ((x) << (n))
	c := ((u8(1)) << (n))
	return (a) | (b) | (c)
}
