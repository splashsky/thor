package main
foreign import libc "system:c"
foreign libc {
@(export) foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
