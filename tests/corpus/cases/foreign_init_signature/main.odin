package main
foreign import libc "system:c"
foreign libc {
@(init) foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
