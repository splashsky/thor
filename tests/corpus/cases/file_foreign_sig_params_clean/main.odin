package main
foreign import libc "system:c"
foreign libc {
	foo :: proc(x : int) -> int ---
}
main :: proc() {
	_ = foo(1);
}
