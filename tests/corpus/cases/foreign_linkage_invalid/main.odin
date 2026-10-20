package main
foreign import libc "system:c"
foreign libc {
@(linkage="bogus") foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
