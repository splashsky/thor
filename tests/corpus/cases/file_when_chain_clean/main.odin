package main
when ODIN_DEBUG {
	A :: 1
} else when ODIN_OS == .Linux {
	A :: 2
} else {
	A :: 3
}
main :: proc() {
	_ = A;
}
