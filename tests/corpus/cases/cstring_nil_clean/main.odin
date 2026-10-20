package main
s: cstring
main :: proc() {
	_ = s == nil;
	_ = s < nil;
}
