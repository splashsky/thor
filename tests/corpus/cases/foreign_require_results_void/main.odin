package main
foreign import libc "system:c"
foreign libc {
@(require_results) foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
