package main
foreign import libc "system:c"
foreign libc {
@(disabled) foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
