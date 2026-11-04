package main

R :: struct(A, B, C: typeid) {}

main :: proc() {
	_ = (R)((int), (1), (bool))
}
