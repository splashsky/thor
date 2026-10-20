package main
when ODIN_OS != .Linux {
	N :: 1
} else {
	N :: 2
}
main :: proc() {
	_ = N;
}
