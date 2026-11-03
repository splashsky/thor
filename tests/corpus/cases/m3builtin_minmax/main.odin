package main

L :: min
#assert(L(3, -2, 4) == -2)
#assert(max(3.0, 4, -2) == 4)
#assert(min("z", "a", "m") == "a")
#assert(max("z", "a", "m") == "z")
#assert(type_of(min(i8(1), i16(1))) == i16)
#assert(type_of(max(i8(1), i16(1))) == i16)

select_values :: proc(a, b: i32) -> (i32, i32) {
	return min(a, b), max(a, b)
}

main :: proc() {}
