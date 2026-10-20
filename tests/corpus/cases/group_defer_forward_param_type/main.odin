package main

Foo :: struct { n: int }

foo :: proc(x: Foo) {
	_ = x
}

main :: proc() {
	f: Foo = {n = 1}
	foo(f)
}
