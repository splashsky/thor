package main
foreign import libc "system:c"
foreign libc {
	foo :: proc() ---
}
main :: proc() {
	foo();
}
