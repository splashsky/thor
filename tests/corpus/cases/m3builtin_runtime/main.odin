package main

#assert(len(string16("A😀B")) == 4)

measure :: proc(s: []u8, d: [dynamic]u8, m: map[int]u8, p: ^[3]u8) {
	a: uint = len(s)
	b: int = len(d)
	c: int = cap(d)
	e: int = len(m)
	f: int = cap(m)
	#assert(cap(^[3]u8) == 3)
	#assert(len(^[3]u8) == 3)
	_ = len(p)
	_, _, _, _, _ = a, b, c, e, f
}

main :: proc() {}
