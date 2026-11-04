package main

pair :: proc() -> (i32, i32) {return 1, 2}

main :: proc() {
	a: [2]i32 = compress_values(pair())
	b: [3]i32 = compress_values(i32(3), pair())
	c := compress_values(i32(3), pair())
	d := compress_values(pair())
	e := compress_values(i32(4), true)
	many: [11]i32
	g := compress_values(expand_values(many))
	#assert(type_of(c) == [3]i32)
	#assert(type_of(d) == struct {v0: i32, v1: i32})
	#assert(type_of(e) == struct {v0: i32, v1: bool})
	#assert(type_of(g.v10) == i32)
	_, _, _, _, _, _ = a, b, c, d, e, g
}
