package p
f :: proc "contextless" (s: cstring, t: cstring16, p: ^u8, q: [^]u16) {
	a := (^byte)(s)
	b := cstring(p)
	c := ([^]u16)(t)
	d := cstring16(q)
	e := rawptr(s)
	z := cstring(e)
	_ = a
	_ = b
	_ = c
	_ = d
	_ = e
	_ = z
}
