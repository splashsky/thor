package main

U :: union { int, string }

main :: proc() {
	u : U = 7
	x := u^
	_ = x
}
