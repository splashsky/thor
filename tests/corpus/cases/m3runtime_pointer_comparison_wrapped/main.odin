package p

P :: distinct ^int
f :: proc(a: ^(int), b: (rawptr), c: [^](int), d: (P)) {
	_ = ((a) == (b))
	_ = ((b) != (a))
	_ = ((a) < (b))
	_ = ((a) == (c))
	_ = ((c) < (a))
	_ = ((d) == (b))
	_ = (((context.temp_allocator.data)) == (a))
}
