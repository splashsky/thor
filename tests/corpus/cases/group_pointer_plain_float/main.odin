package main

foo_int :: proc(x: ^int) {}
foo_str :: proc(x: ^string) {}
Foo :: proc{foo_int, foo_str}

main :: proc() {
	x := 1.5
	Foo(x)
}
