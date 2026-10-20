package main
when ODIN_DEBUG {
	D :: 1
} else {
	D :: 2
}
main :: proc() {
	_ = D;
}
