package main

foo_int :: proc(x: ^int) {}
Foo :: proc{foo_int}

main :: proc() {
	i := 42
	Foo(x = i)
}
