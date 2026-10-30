package main
E :: enum { A, B, C }
main :: proc() {
	x: E = .B;
	m := min(x, 0);
}
