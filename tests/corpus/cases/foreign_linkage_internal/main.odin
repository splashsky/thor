package main
foreign import libc "system:c"
foreign libc {
@(linkage="internal") foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
