package main

foo_int :: proc(x: ^int) {}
foo_f64 :: proc(x: ^f64) {}
Foo :: proc{foo_int, foo_f64}

main :: proc() {
	Foo(true)
}
