package main

main :: proc() {
	foo := proc(x: zzz) {
		_, _ = x
	}
	foo(1)
}
