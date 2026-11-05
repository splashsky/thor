package p

f :: proc(x: u8) {
	_ = (x) >> (-1)
	_ = (x) << (1025)
}
