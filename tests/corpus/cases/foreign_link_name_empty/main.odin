package main
foreign import libc "system:c"
foreign libc {
@(link_name="") foo :: proc(x: int) ---
}
main :: proc() {
foo(1)
}
