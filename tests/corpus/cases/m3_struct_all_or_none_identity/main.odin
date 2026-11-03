package main

f :: proc(a: struct #all_or_none {x: int}) {
	b: struct {x: int} = a
	_ = b
}

main :: proc() {}
