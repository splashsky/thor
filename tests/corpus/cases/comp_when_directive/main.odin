package main

when ODIN_OS == .Linux {
	f :: #force_inline proc(x: int) -> int {
		return x + 1
	}
} else {
	f :: proc(x: int) -> int {
		return x - 1
	}
}

main :: proc() {
	y := f(41)
	_ = y
}
