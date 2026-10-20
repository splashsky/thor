package main
E :: enum { A, B }
main :: proc() {
	x := E{A};
	_ = x;
}
