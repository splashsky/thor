package main
when ODIN_OS == .Windows {
	X :: 1
} else {
	X :: 2
}
main :: proc() {
	_ = X;
}
