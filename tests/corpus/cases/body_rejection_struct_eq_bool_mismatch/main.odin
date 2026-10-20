package main
S :: struct { x: int }
main :: proc() {
	s: S;
	b: bool;
	_ = s == b;
}
