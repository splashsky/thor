package p

f :: proc "contextless" (v: (u8)) {
	a: (#simd[16]u8) = (u8((255)))
	b: (#simd[16]u8) = (v)
	c: (#simd[16]u8) = (255)
	d: ([4]u8) = (v)
	_, _, _, _ = (a), (b), (c), (d)
}
