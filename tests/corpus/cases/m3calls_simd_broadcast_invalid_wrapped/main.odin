package p

f :: proc "contextless" () {
	v: (#simd[16]u8) = (u16((1)))
	_ = (v)
}
