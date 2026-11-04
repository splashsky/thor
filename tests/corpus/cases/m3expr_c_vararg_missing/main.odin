package main

f :: proc "c" (n: int, #c_vararg items: ..int) {}

main :: proc() {
	f()
	(f)()
}
