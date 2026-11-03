package main

view_data :: proc(s: []u8, d: [dynamic]i32, p: ^[3]u16, mp: [^][3]i8, mat: ^matrix[2, 2]i32, text: string, wide: string16) {
	a: [^]u8 = raw_data(s)
	b: [^]i32 = raw_data(d)
	c: [^]u16 = raw_data(p)
	e: [^]i8 = raw_data(mp)
	f: [^]u8 = raw_data(text)
	g: [^]u16 = raw_data(wide)
	h: [^]i32 = raw_data(mat)
	_, _, _, _, _, _, _ = a, b, c, e, f, g, h
}

main :: proc() {}
