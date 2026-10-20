package main

foo_int :: proc(x: ^int) {}
foo_str :: proc(x: ^string) {}
Foo :: proc{foo_int, foo_str}

main :: proc() {
	c: int : 42
	Foo(c)
}
