package main
when ODIN_ARCH == .amd64 {
	R :: 1
} else {
	R :: 2
}
main :: proc() {
	_ = R;
}
