package main

foo :: proc(x: i32) {
}

main :: proc() {
	x := 1
	foo(asm {
		x
	})
}
