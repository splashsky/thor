package main

R :: struct(A, B, C: typeid) {}

main :: proc() {
	_ = R(true, 1, false)
}
