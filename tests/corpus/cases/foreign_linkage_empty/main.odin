package main
foreign import libc "system:c"
foreign libc {
@(linkage="") foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
