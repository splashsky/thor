package main
main :: proc() {
	w: i64
	x := transmute(^int)w;
	_ = x;
}
