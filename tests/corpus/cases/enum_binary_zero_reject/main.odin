package main
E :: enum { A, B, C }
main :: proc() {
	x: E = .B;
	y := x + 0;
}
