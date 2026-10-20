package main
s: cstring
main :: proc() {
	_ = s == "lit";
	_ = s != "lit";
	_ = s < "lit";
}
