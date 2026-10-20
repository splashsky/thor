package main
foreign import libc "system:c"
foreign libc {
	bar : i32
}
main :: proc() {
	_ = bar;
}
