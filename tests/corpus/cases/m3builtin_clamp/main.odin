package main

Count :: distinct i32
#assert(clamp(3, 0, 10) == 3)
#assert(clamp(-4, 0, 10) == 0)
#assert(clamp(20, 0, 10) == 10)
#assert(clamp(3, 9, 1) == 9)
#assert(type_of(clamp(i8(1), i16(1), i32(1))) == i8)
#assert(type_of(clamp(i8(1), i16(2), i32(1))) == i16)
#assert(clamp("b", "a", "c") == "b")
#assert(clamp("b", "c", "a") == "c")

bounded :: proc(x: Count) -> Count {
	return clamp(x, 0, 10)
}

main :: proc() {}
