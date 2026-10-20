package main

foo_i32 :: proc(x: ^i32) {}
foo_str :: proc(x: ^string) {}
Foo :: proc{foo_i32, foo_str}

main :: proc() {
	v := 7
	Foo(v)
}
