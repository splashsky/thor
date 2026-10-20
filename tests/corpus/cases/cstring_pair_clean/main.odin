package main
s: cstring
r: cstring
main :: proc() {
	_ = s == r;
	_ = s < r;
}
