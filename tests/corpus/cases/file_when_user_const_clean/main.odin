package main
C :: ODIN_OS == .Windows
when C {
	U :: 1
} else {
	U :: 2
}
main :: proc() {
	_ = U;
}
