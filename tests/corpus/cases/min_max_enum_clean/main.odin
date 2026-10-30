package main
E :: enum { A, B, C }
main :: proc() {
	a := min(E.A, E.B);
	b := max(E.A, E.B, E.C);
	x: E = .B;
	c := min(x, x);
	_, _, _ = a, b, c;
}
