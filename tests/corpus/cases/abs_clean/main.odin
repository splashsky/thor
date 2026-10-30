package main
main :: proc() {
	a := abs(-5);
	y: uint = abs(-5);
	b: i32 = -5;
	c := abs(b);
	_, _, _ = a, y, c;
}
