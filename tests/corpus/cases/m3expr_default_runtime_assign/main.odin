package main

p: ^int

f :: proc "contextless" (value: rawptr = p) -> rawptr {
	return value
}

main :: proc() {
	assert(f() == nil)
	assert((f)() == nil)
}
