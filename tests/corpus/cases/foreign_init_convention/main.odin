package main
foreign import libc "system:c"
foreign libc {
@(init)
foo :: proc() ---
}
main :: proc() {
foo()
}
