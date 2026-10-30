package main
main :: proc() {
	a := clamp(5, 1, 10);
	y: int = clamp(0, 1.0, 10);
	z: f64 = clamp(15, 1, 10.5);
	_, _, _ = a, y, z;
}
