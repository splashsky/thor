package main
foreign import libc "system:c"
foreign libc {
@(static) bar : i32
}
main :: proc() {
_ = bar
}
