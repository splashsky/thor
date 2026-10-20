package main
main :: proc() {
	s := cstring("hi");
	x := cast(string)s;
	_ = x;
}
