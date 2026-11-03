package main

pick :: proc(v: [3]i32, index: int) {
	_ = swizzle(v, index, 0)
}

main :: proc() {}
