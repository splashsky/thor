package main

foo :: proc(x: i32) {
}

main :: proc() {
	foo(asm() -> i32 {
	})
}
