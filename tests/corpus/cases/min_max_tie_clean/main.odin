package main
X : i32 : 5
main :: proc() {
	Q1 :: min(X, 5);
	y1: f64 = Q1;
	Q2 :: max(X, 5);
	y2: f64 = Q2;
	_, _ = y1, y2;
}
